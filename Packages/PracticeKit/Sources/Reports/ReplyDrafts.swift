import Foundation
import Journal

/// Each report's reply as it was last sent, kept in the reviewer's library
/// by the report's identity: a report opened again goes on from it, so
/// every comment and mark keeps the identity it was first sent with, and
/// the reply sent again is taken in once.
public struct ReplyDrafts: Sendable {
    /// Where the replies are kept.
    public let folder: URL

    /// The replies kept in `folder`.
    public init(folder: URL) {
        self.folder = folder
    }

    /// The replies kept in the library at `library`, beside its journal.
    public init(inLibrary library: URL) {
        self.init(
            folder: library.appending(path: ".practicekit/replies", directoryHint: .isDirectory))
    }

    /// Why the reply kept for a report wasn't read.
    public enum Failure: Error, Equatable {
        /// The file is there but couldn't be read: its drive is gone, say.
        /// It is left as it is, to try again.
        case unreadable
        /// The file isn't a reply at all: damaged. It was set aside beside
        /// it under the name `setAside`, so the next reply kept never
        /// replaces it.
        case damaged(setAside: String)
        /// The file is a reply a newer PracticeKit kept, whose fields may
        /// mean something else here. It is left as it is, for that version
        /// to go on from, and never kept over.
        case newerVersion
    }

    /// The reply to `report` as last sent; a blank one when none was.
    public func draft(for report: PracticeReport) throws(Failure) -> ReplyDraft {
        let file = file(for: report)
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return ReplyDraft()
        } catch {
            throw .unreadable
        }
        do {
            return try FileCoding.decoder.decode(ReplyDraft.self, from: data)
        } catch {
            if Self.isNewerVersion(data) { throw .newerVersion }
            throw .damaged(setAside: try Self.setAside(file))
        }
    }

    /// The version a kept reply says it was kept by, alone.
    private struct KeptVersion: Decodable {
        let version: Int?
    }

    /// Whether `data` is a reply a newer version kept.
    private static func isNewerVersion(_ data: Data) -> Bool {
        do {
            let kept = try FileCoding.decoder.decode(KeptVersion.self, from: data)
            return (kept.version ?? 1) > ReplyDraft.currentVersion
        } catch {
            // Not a reply at all, so no version's: damaged.
            return false
        }
    }

    /// Moves the kept reply at `file` to a free name beside it, and
    /// returns the name: "<report>.damaged.json", then "<report>.damaged
    /// 2.json". Neither is a kept reply's name, so no report goes on from
    /// it, but a backup carries it as it is.
    private static func setAside(_ file: URL) throws(Failure) -> String {
        let folder = file.deletingLastPathComponent()
        let base = file.deletingPathExtension().lastPathComponent
        let name = { (number: Int) in
            number == 1 ? "\(base).damaged.json" : "\(base).damaged \(number).json"
        }
        var number = 1
        while FileManager.default.fileExists(
            atPath: folder.appending(path: name(number)).path(percentEncoded: false))
        {
            number += 1
        }
        let free = name(number)
        do {
            try FileManager.default.moveItem(at: file, to: folder.appending(path: free))
        } catch {
            throw .unreadable
        }
        return free
    }

    /// Keeps `draft` as the reply to `report` last sent; never over one
    /// a newer version kept (``Failure/newerVersion``).
    public func keep(_ draft: ReplyDraft, for report: PracticeReport) throws {
        let file = file(for: report)
        if let kept = FileManager.default.contents(atPath: file.path(percentEncoded: false)),
            Self.isNewerVersion(kept)
        {
            throw Failure.newerVersion
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileCoding.encoder.encode(draft).write(to: file, options: .atomic)
    }

    /// Every reply kept, and every one set aside, as its file's text, by
    /// the file's name: what a backup carries. None when nothing was ever
    /// sent.
    public func allKept() throws -> [String: String] {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: folder.path(percentEncoded: false))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return [:]
        }
        return try names.filter(Self.isCarried).reduce(into: [:]) { kept, name in
            kept[name] = try String(contentsOf: folder.appending(path: name), encoding: .utf8)
        }
    }

    /// Keeps each of `kept`, by file name as ``allKept()`` gave it, that
    /// isn't kept here already: one here is as new or newer. A name that
    /// isn't a report's reply, or one set aside, is passed over. Returns
    /// how many were kept.
    public func restore(_ kept: [String: String]) throws -> Int {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var restored = 0
        for (name, text) in kept where Self.isCarried(name) {
            let file = folder.appending(path: name)
            guard !FileManager.default.fileExists(atPath: file.path(percentEncoded: false))
            else { continue }
            try text.write(to: file, atomically: true, encoding: .utf8)
            restored += 1
        }
        return restored
    }

    private func file(for report: PracticeReport) -> URL {
        folder.appending(path: "\(report.id.uuidString).json")
    }

    /// Whether `name` is a reply's file, "<report>.json", or one set
    /// aside, "<report>.damaged.json" or "<report>.damaged 2.json": a
    /// report's identity first, so nothing else is carried and no name
    /// leaves the folder.
    private static func isCarried(_ name: String) -> Bool {
        guard let match = name.wholeMatch(of: /(?<report>[^.]+)(\.damaged( [0-9]+)?)?\.json/)
        else { return false }
        return UUID(uuidString: String(match.report)) != nil
    }
}
