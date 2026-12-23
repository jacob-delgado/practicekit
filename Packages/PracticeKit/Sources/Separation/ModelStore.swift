import CryptoKit
import Foundation

/// Installs models into a folder: downloads each file (resuming a partial one),
/// checks its size and SHA-256, and only then makes the model available. A
/// model that is present but unverified is never returned.
public actor ModelStore {
    /// Why a model could not be installed.
    public enum Failure: Error, Equatable {
        /// A downloaded file was not the published size.
        case sizeMismatch(file: String, expected: Int64, actual: Int64)
        /// A downloaded file's contents did not match the published checksum.
        case checksumMismatch(file: String)
    }

    private let root: URL
    private let transport: any DownloadTransport
    private static let marker = ".verified"

    /// A store keeping models under `root`, downloading with `transport`.
    public init(root: URL, transport: any DownloadTransport = URLSessionTransport()) {
        self.root = root
        self.transport = transport
    }

    /// The standard store: `~/Library/Application Support/PracticeKit/Models`.
    public static func standard(fileManager: FileManager = .default) throws -> ModelStore {
        let support = try fileManager.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
            create: true)
        return ModelStore(root: support.appending(path: "PracticeKit/Models"))
    }

    /// The folder the models are kept in.
    public nonisolated var folder: URL { root }

    /// The installed model's folder, or nil if it is missing or incomplete.
    public func installedURL(for asset: ModelAsset) -> URL? {
        let folder = root.appending(path: asset.name)
        let complete =
            exists(folder.appending(path: Self.marker))
            && asset.files.allSatisfy { size(of: folder.appending(path: $0.path)) == $0.size }
        return complete ? folder : nil
    }

    /// Whether the model installed for `asset` is whole: installed, and
    /// each file its published size and checksum, as when it was
    /// installed. Reads every byte, so it takes seconds for a large model.
    public func isIntact(_ asset: ModelAsset) -> Bool {
        guard let folder = installedURL(for: asset) else { return false }
        return asset.files.allSatisfy { file in
            do {
                return try Self.sha256(of: folder.appending(path: file.path)) == file.sha256
            } catch {
                // A file that can't be read isn't whole.
                return false
            }
        }
    }

    /// Installs `asset` if it is not already, reporting progress from 0 to 1,
    /// and returns its folder. Cancelling stops it before the next file and
    /// installs nothing; what was downloaded is kept, so the next install
    /// carries on from there.
    public func install(
        _ asset: ModelAsset, progress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> URL {
        if let installed = installedURL(for: asset) {
            progress(1)
            return installed
        }
        let staging = root.appending(path: ".staging").appending(path: asset.name)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        var done: Int64 = 0
        for file in asset.files {
            try Task.checkCancellation()
            try await fetch(file, of: asset, into: staging, done: done, progress: progress)
            done += file.size
        }
        try Task.checkCancellation()
        progress(1)
        return try promote(asset, from: staging)
    }

    /// Deletes an installed model: its marker first, so one that can't all
    /// be deleted, a file locked, isn't found installed after, and is
    /// downloaded again.
    public func remove(_ asset: ModelAsset) throws {
        let folder = root.appending(path: asset.name)
        let marker = folder.appending(path: Self.marker)
        if exists(marker) { try FileManager.default.removeItem(at: marker) }
        if exists(folder) { try FileManager.default.removeItem(at: folder) }
    }

    private func fetch(
        _ file: ModelAsset.File, of asset: ModelAsset, into staging: URL, done: Int64,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let destination = staging.appending(path: file.path)
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        var start = size(of: destination) ?? 0
        if start > file.size {
            try FileManager.default.removeItem(at: destination)
            start = 0
        }
        if start < file.size {
            let total = Double(asset.totalSize)
            let before = done + start
            try await transport.download(
                try asset.url(for: file), resumingAt: start, appendingTo: destination
            ) { received in
                progress(min(1, Double(before + received) / total))
            }
        }
        try verify(file, at: destination)
    }

    private func verify(_ file: ModelAsset.File, at url: URL) throws {
        let actual = size(of: url) ?? 0
        guard actual == file.size else {
            try FileManager.default.removeItem(at: url)
            throw Failure.sizeMismatch(file: file.path, expected: file.size, actual: actual)
        }
        guard try Self.sha256(of: url) == file.sha256 else {
            try FileManager.default.removeItem(at: url)
            throw Failure.checksumMismatch(file: file.path)
        }
    }

    private func promote(_ asset: ModelAsset, from staging: URL) throws -> URL {
        FileManager.default.createFile(
            atPath: staging.appending(path: Self.marker).path(percentEncoded: false),
            contents: Data())
        let folder = root.appending(path: asset.name)
        if exists(folder) { try FileManager.default.removeItem(at: folder) }
        try FileManager.default.moveItem(at: staging, to: folder)
        return folder
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    /// The size of the file at `url`; nil when there is none, or none that
    /// can be measured, so it is downloaded again.
    private func size(of url: URL) -> Int64? {
        do {
            let attributes = try FileManager.default.attributesOfItem(
                atPath: url.path(percentEncoded: false))
            return (attributes[.size] as? NSNumber)?.int64Value
        } catch {
            return nil
        }
    }

    /// Closes a file that was only read: reading is finished, so a close
    /// that fails loses nothing.
    private static func close(_ handle: FileHandle) {
        do {
            try handle.close()
        } catch {
            // Nothing to lose: see above.
        }
    }

    /// The SHA-256 of a file, read in 4 MB pieces so a large model does not
    /// have to fit in memory.
    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { Self.close(handle) }
        var hasher = SHA256()
        while let data = try handle.read(upToCount: 4 << 20), !data.isEmpty {
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
