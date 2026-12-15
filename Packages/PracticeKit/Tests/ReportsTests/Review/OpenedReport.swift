import Foundation
import Journal
import Reports

/// A report on Sam's week with one session, and a folder of its own for
/// the replies kept, under `root`: the replies' and the review window's
/// tests open it.
@MainActor
struct OpenedReport {
    /// The Monday of Sam's session.
    static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    /// The week the report is of.
    static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    let root: URL
    let report: PracticeReport
    let drafts: ReplyDrafts

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "ReviewModel-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Green Day/Basket Case",
            steps: [("song", 10)], at: OpenedReport.monday)
        try journal.finish(session, at: OpenedReport.monday + 600, pausedSeconds: 0)
        report = try PracticeReport.make(from: journal, for: sam, in: OpenedReport.week)
        drafts = ReplyDrafts(
            folder: root.appending(path: "replies", directoryHint: .isDirectory))
    }

    /// The window on the report, its replies kept in `drafts`.
    func model() -> ReviewModel {
        ReviewModel(url: root, readReport: { [report] _ in report }, drafts: drafts)
    }

    /// Where the reply to the report as sent is kept.
    var keptFile: URL { file(of: .sent) }

    /// Where `copy` of the reply to the report is kept.
    func file(of copy: ReplyDrafts.Copy) -> URL {
        let name = copy == .sent ? "" : ".written"
        return drafts.folder.appending(path: "\(report.id.uuidString)\(name).json")
    }

    /// Leaves `copy` of the reply, kept, one no version can read.
    func damageTheKeptReply(_ copy: ReplyDrafts.Copy = .sent) throws {
        try FileManager.default.createDirectory(
            at: drafts.folder, withIntermediateDirectories: true)
        try "not a reply".write(to: file(of: copy), atomically: true, encoding: .utf8)
    }

    /// Leaves `copy` of the reply, kept, one a newer version wrote.
    func keepTheReplyAsANewerVersion(_ copy: ReplyDrafts.Copy = .sent) throws {
        try FileManager.default.createDirectory(
            at: drafts.folder, withIntermediateDirectories: true)
        try #"{ "version" : 99, "written" : [] }"#.write(
            to: file(of: copy), atomically: true, encoding: .utf8)
    }

    /// Lets no one read `copy` of the reply, kept, as on a drive that is
    /// gone, or, `readable`, lets it be read again.
    func lockTheKeptReply(_ copy: ReplyDrafts.Copy = .sent, readable: Bool = false) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: readable ? 0o644 : 0],
            ofItemAtPath: file(of: copy).path(percentEncoded: false))
    }

    /// Lets nothing be added to, moved or removed from the folder the
    /// replies are kept in, as on a drive that is gone, or, `writable`,
    /// lets it be again.
    func lockTheRepliesFolder(writable: Bool = false) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: writable ? 0o755 : 0o555],
            ofItemAtPath: drafts.folder.path(percentEncoded: false))
    }

    /// The comments a send of `draft` would carry.
    func comments(of draft: ReplyDraft) -> [PracticeReport.Comment] {
        draft.reply(to: report, by: "Ms. Lee", at: OpenedReport.monday).comments
    }
}
