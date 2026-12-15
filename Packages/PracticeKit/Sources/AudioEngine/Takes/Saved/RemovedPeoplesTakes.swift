import Foundation
import Library
import Synchronization

/// The takes of people removed from a library, deleted from every song
/// with them, and the list of those whose takes are still to delete. The
/// list is kept in the library (`.practicekit/takes-to-delete.json`), so
/// a deletion cut short, by Quit, a crash, a drive that went or a folder
/// that couldn't be opened, goes on as the library next opens.
public struct RemovedPeoplesTakes: Sendable {
    /// A person removed whose takes are still to delete.
    public struct Removed: Codable, Equatable, Sendable {
        /// Their ID, which the folders of their takes are named for.
        public let id: UUID
        /// Their name, to say whose takes couldn't be deleted.
        public let name: String

        /// `name`, whose ID was `id`.
        public init(id: UUID, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// Why a removed person's takes weren't all deleted; they stay listed,
    /// to delete again. Folders in the library that couldn't be opened,
    /// and songs' folders their takes couldn't be deleted from, throw
    /// ``LibraryProblems/FoldersNotOpened`` instead, naming them.
    public enum DeleteFailure: Error, Equatable {
        /// The library's folder isn't there: its drive was disconnected,
        /// most likely. Nothing was deleted, as no song could be seen.
        case libraryGone
        /// A take of theirs was still being saved after the wait, to be
        /// written after their folders went.
        case stillSaving
    }

    private let location: LibraryLocation
    /// Held while the list is read, changed and written, so two deletions
    /// never write over each other's change.
    private static let listLock = Mutex(())

    /// The removed people's takes of the library at `location`.
    public init(in location: LibraryLocation) {
        self.location = location
    }

    /// Lists `person`, to be removed, as having takes to delete: before
    /// they are removed, so no removal ever leaves takes no list names. A
    /// person listed already stays listed once.
    public func add(_ person: Removed) throws {
        try Self.listLock.withLock { _ in
            var waiting = try read()
            guard !waiting.contains(where: { $0.id == person.id }) else { return }
            waiting.append(person)
            try write(waiting)
        }
    }

    /// The people removed whose takes are still to delete, in the order
    /// they were listed.
    public func waiting() throws -> [Removed] {
        try Self.listLock.withLock { _ in try read() }
    }

    /// Deletes `person`'s takes from every song in the library, once every
    /// take of theirs being saved is (`limit` at most), then stops listing
    /// them.
    /// Throws, listing them still, when the library's folder isn't there,
    /// a folder in it can't be opened, a song's takes of theirs can't be
    /// deleted, or a take is still being saved: the rest are deleted all
    /// the same.
    @concurrent
    public func delete(
        _ person: Removed, waitingAtMost limit: DispatchTimeInterval = .seconds(10)
    ) async throws {
        let stillSaving = await TakeSaves.stillSaving(recordedBy: person.id, after: limit)
        guard FileManager.default.fileExists(atPath: location.folder.path(percentEncoded: false))
        else { throw DeleteFailure.libraryGone }
        let scan = try LibraryScanner.scan(in: location)
        let left = scan.songs.filter { song in
            do {
                try TakeFiles.deleteAll(recordedBy: person.id, in: song.folder)
                return false
            } catch {
                // Named in the failure, to delete again; the rest go on.
                return true
            }
        }
        let notReached = scan.unopenedFolders + left.map(\.relativePath)
        guard notReached.isEmpty else {
            throw LibraryProblems.FoldersNotOpened(notReached, in: location.folder)
        }
        guard stillSaving.isEmpty else { throw DeleteFailure.stillSaving }
        try forget(person)
    }

    /// Stops listing `person`, their takes all deleted.
    private func forget(_ person: Removed) throws {
        try Self.listLock.withLock { _ in
            try write(try read().filter { $0.id != person.id })
        }
    }

    /// The list, in the library's own folder.
    private var listFile: URL {
        location.folder.appending(path: ".practicekit/takes-to-delete.json")
    }

    private func read() throws -> [Removed] {
        let data: Data
        do {
            data = try Data(contentsOf: listFile)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // Nobody's takes are left to delete.
            return []
        }
        return try JSONDecoder().decode([Removed].self, from: data)
    }

    private func write(_ waiting: [Removed]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            // Never the library's own folder: one gone isn't made again.
            try FileManager.default.createDirectory(
                at: listFile.deletingLastPathComponent(), withIntermediateDirectories: false)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            // There already, with the journal.
        }
        try encoder.encode(waiting).write(to: listFile, options: .atomic)
    }
}
