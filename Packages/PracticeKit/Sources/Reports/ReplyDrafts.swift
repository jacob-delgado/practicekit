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

    /// The reply to `report` as last sent; a blank one when none was.
    public func draft(for report: PracticeReport) throws -> ReplyDraft {
        let data: Data
        do {
            data = try Data(contentsOf: file(for: report))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return ReplyDraft()
        }
        return try FileCoding.decoder.decode(ReplyDraft.self, from: data)
    }

    /// Keeps `draft` as the reply to `report` last sent.
    public func keep(_ draft: ReplyDraft, for report: PracticeReport) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileCoding.encoder.encode(draft).write(to: file(for: report), options: .atomic)
    }

    /// Every reply kept, as its file's text, by the file's name: what a
    /// backup carries. None when nothing was ever sent.
    public func allKept() throws -> [String: String] {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: folder.path(percentEncoded: false))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return [:]
        }
        return try names.filter(Self.isKeptName).reduce(into: [:]) { kept, name in
            kept[name] = try String(contentsOf: folder.appending(path: name), encoding: .utf8)
        }
    }

    /// Keeps each of `kept`, by file name as ``allKept()`` gave it, that
    /// isn't kept here already: one here is as new or newer. A name that
    /// isn't a report's reply is passed over. Returns how many were kept.
    public func restore(_ kept: [String: String]) throws -> Int {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var restored = 0
        for (name, text) in kept where Self.isKeptName(name) {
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

    /// Whether `name` is a reply's file: a report's identity, then
    /// ".json", so nothing else is carried and no name leaves the folder.
    private static func isKeptName(_ name: String) -> Bool {
        name.hasSuffix(".json") && UUID(uuidString: String(name.dropLast(5))) != nil
    }
}
