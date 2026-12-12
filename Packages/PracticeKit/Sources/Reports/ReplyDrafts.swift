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

    private func file(for report: PracticeReport) -> URL {
        folder.appending(path: "\(report.id.uuidString).json")
    }
}
