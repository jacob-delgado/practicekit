import Foundation
import SwiftData

/// The journal's folder and the files SwiftData keeps in it, checked with
/// FileManager alone before any is read, then opened: read-only first, so
/// a store SwiftData would migrate is refused and left as it was.
struct StoreFolder {
    /// The least free space an open asks for: a decade's journal is under
    /// 90 MB, and a save needs far less.
    static let leastFreeBytes: Int64 = 100_000_000

    let folder: URL

    init(_ folder: URL) {
        self.folder = Self.withoutTrailingSlash(folder)
    }

    /// `folder` without the slash a folder's URL ends with, so a file at
    /// the folder's place is found, and moved, not missed.
    static func withoutTrailingSlash(_ folder: URL) -> URL {
        folder.deletingLastPathComponent()
            .appending(path: folder.lastPathComponent, directoryHint: .notDirectory)
    }

    var store: URL { folder.appending(path: "journal.store") }
    private var log: URL { folder.appending(path: "journal.store-wal") }
    private var sharedMemory: URL { folder.appending(path: "journal.store-shm") }
    private var versionFile: URL { folder.appending(path: "journal.version") }

    /// Opens the store, for a build whose journal is `current`: its
    /// version file read, a newer one refused before anything else of it
    /// is touched; checked; opened read-only, and, kept last by a build
    /// whose raw values differ, refused as newer if it holds a value only
    /// a newer build writes; then opened to save; and its version file
    /// written, before any row of this build's, if it had none, or named
    /// another shape of this version that SwiftData reads as it is, or
    /// another build's values. One of an earlier version, or of this
    /// version and another shape SwiftData can't read as it is, is set
    /// aside at `now`, and a new one made.
    func open(
        _ schema: Schema, as current: VersionFile, at now: Date
    ) throws(Journal.OpenFailure) -> ModelContainer {
        try makeFolder()
        if let unavailability = whyUnavailable() { throw .unavailable(unavailability) }
        let found = try readVersion()
        if let found {
            if found.version > current.version { throw .newer }
            if found.version < current.version {
                return try setAsideAsEarlier(schema, as: current, at: now)
            }
        }
        try checkComplete()
        // A fingerprint is SwiftData's description of the schema, on this
        // Mac: of this version, the read-only open decides.
        if exists(store) {
            let readOnly: ModelContainer
            do {
                readOnly = try openReadOnly(schema)
            } catch {
                guard let found, found.shape != current.shape else { throw error }
                return try setAsideAsEarlier(schema, as: current, at: now)
            }
            // Each build writes only raw values it has, and names its own
            // here before it writes any, while `journal.lock` keeps every
            // other copy out: under this build's, the rows hold none other.
            if found?.values != current.values { try refuseValuesOfANewerBuild(in: readOnly) }
        }
        let container: ModelContainer
        do {
            container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: store, cloudKitDatabase: .none))
        } catch {
            throw .couldNotOpen
        }
        if found != current { try write(current) }
        return container
    }

    /// Sets the journal aside as of an earlier version, at `now`, and
    /// opens a new one in its place.
    private func setAsideAsEarlier(
        _ schema: Schema, as current: VersionFile, at now: Date
    ) throws(Journal.OpenFailure) -> ModelContainer {
        try SetAside(folder).replace(because: .earlierVersion, at: now) {
            () throws(Journal.OpenFailure) in
            try open(schema, as: current, at: now)
        }
    }

    /// What stands in the way of reading and writing the folder, if
    /// anything: a folder at a file's place, or a file at the folder's; a
    /// folder or file that can't be read or written; a disk under
    /// ``leastFreeBytes`` free.
    func whyUnavailable() -> Journal.Unavailability? {
        guard exists(folder) else { return nil }
        guard isFolder(folder) else { return .inTheWay(folder) }
        if let inTheWay = [store, log, sharedMemory].first(where: isFolder) {
            return .inTheWay(inTheWay)
        }
        let files = [folder] + [store, log, sharedMemory, versionFile].filter(exists)
        if !files.allSatisfy(isReadableAndWritable) { return .noPermission }
        if isFull(folder) { return .full }
        return nil
    }

    /// Makes the folder if there is none.
    private func makeFolder() throws(Journal.OpenFailure) {
        var isFolder: ObjCBool = false
        if FileManager.default.fileExists(
            atPath: folder.path(percentEncoded: false), isDirectory: &isFolder)
        {
            guard isFolder.boolValue else { throw .unavailable(.inTheWay(folder)) }
            return
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw .unavailable(isFull(folder.deletingLastPathComponent()) ? .full : .noPermission)
        }
    }

    /// Throws `incomplete` for a log with no store, or an empty store with
    /// a log that isn't; removes an empty store alone, as a create that
    /// failed on a full disk leaves, so a new one is made.
    private func checkComplete() throws(Journal.OpenFailure) {
        guard let storeSize = try size(of: store) else {
            if exists(log) || exists(sharedMemory) { throw .incomplete }
            return
        }
        guard storeSize == 0 else { return }
        if let logSize = try size(of: log), logSize > 0 { throw .incomplete }
        do {
            for file in [store, log, sharedMemory] where exists(file) {
                try FileManager.default.removeItem(at: file)
            }
        } catch {
            throw .couldNotOpen
        }
    }

    /// The version file, nil when there is none.
    private func readVersion() throws(Journal.OpenFailure) -> VersionFile? {
        guard exists(versionFile) else { return nil }
        let text: String
        do {
            text = try String(contentsOf: versionFile, encoding: .utf8)
        } catch {
            throw .couldNotOpen
        }
        guard let found = VersionFile(text) else { throw .couldNotOpen }
        return found
    }

    /// Opens the store read-only, for the open to read before it saves:
    /// SwiftData throws rather than migrate it, and leaves it as it was.
    private func openReadOnly(_ schema: Schema) throws(Journal.OpenFailure) -> ModelContainer {
        do {
            return try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: store, allowsSave: false, cloudKitDatabase: .none))
        } catch {
            throw .couldNotOpen
        }
    }

    /// Refuses, as newer, a store holding a raw value no case of its enum
    /// has: only a newer PracticeKit writes one, as a raw value added
    /// raises no version. Start Over, which `couldNotOpen` offers, would
    /// set aside a journal the newer build still reads.
    private func refuseValuesOfANewerBuild(
        in container: ModelContainer
    ) throws(Journal.OpenFailure) {
        let holdsThem: Bool
        do {
            holdsThem = try Journal.holdsValuesOfANewerBuild(in: container)
        } catch {
            throw .couldNotOpen
        }
        if holdsThem { throw .newer }
    }

    /// Writes `version` as the folder's version file, whole or not at all.
    private func write(_ version: VersionFile) throws(Journal.OpenFailure) {
        do {
            try Data(version.text.utf8).write(to: versionFile, options: .atomic)
        } catch {
            throw Journal.whyUnavailable(in: folder).map { .unavailable($0) } ?? .couldNotOpen
        }
    }

    private func isReadableAndWritable(_ file: URL) -> Bool {
        let path = file.path(percentEncoded: false)
        return FileManager.default.isReadableFile(atPath: path)
            && FileManager.default.isWritableFile(atPath: path)
    }

    private func exists(_ file: URL) -> Bool {
        FileManager.default.fileExists(atPath: file.path(percentEncoded: false))
    }

    private func isFolder(_ url: URL) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(
            atPath: url.path(percentEncoded: false), isDirectory: &isFolder) && isFolder.boolValue
    }

    /// The size of `file` in bytes; nil when there is none.
    private func size(of file: URL) throws(Journal.OpenFailure) -> Int64? {
        guard exists(file) else { return nil }
        do {
            let attributes = try FileManager.default.attributesOfItem(
                atPath: file.path(percentEncoded: false))
            return (attributes[.size] as? NSNumber)?.int64Value ?? 0
        } catch {
            throw .couldNotOpen
        }
    }

    /// Whether the disk `url` is on has under ``leastFreeBytes`` free.
    /// The room for what matters counts what the system would clear to
    /// make it, but a disk other than the system's says none at all, so
    /// the larger of it and the plain room free is read. A disk that
    /// won't say isn't full: a save on it says when it is, and closes the
    /// journal.
    private func isFull(_ url: URL) -> Bool {
        let values: URLResourceValues
        do {
            values = try url.resourceValues(forKeys: [
                .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
            ])
        } catch {
            return false
        }
        let free = [
            values.volumeAvailableCapacityForImportantUsage,
            values.volumeAvailableCapacity.map(Int64.init),
        ].compactMap(\.self).max()
        return free.map { $0 < Self.leastFreeBytes } ?? false
    }
}
