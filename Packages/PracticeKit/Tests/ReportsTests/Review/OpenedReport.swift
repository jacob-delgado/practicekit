import Foundation
import Journal
import PracticeVocabulary
import Reports

/// The song "Basket Case" names in these tests.
private let basketCase = SongID()

/// A report on Sam's week with one session, and a library of its own for
/// the replies kept, on a drive mounted under `root`: the replies' and
/// the review window's tests open it.
@MainActor
struct OpenedReport {
    /// The Monday of Sam's session.
    static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    /// The week the report is of.
    static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// Who reviews the report, unless a test names another.
    static let reviewer = "Ms. Lee"

    let root: URL
    let report: PracticeReport
    /// Where the reviewer's replies to the report are kept.
    let drafts: ReplyDrafts

    /// Where drives are mounted, as `/Volumes` is: nothing but a drive
    /// is made in it.
    private var volumes: URL { root.appending(path: "Volumes", directoryHint: .isDirectory) }
    /// The library, on a drive of its own.
    var library: URL { volumes.appending(path: "Library", directoryHint: .isDirectory) }
    /// Where the drive is while it's unplugged.
    private var unplugged: URL { root.appending(path: "Unplugged", directoryHint: .isDirectory) }

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "ReviewModel-\(UUID().uuidString)", directoryHint: .isDirectory)
        drafts = ReplyDrafts(
            inLibrary: root.appending(path: "Volumes/Library"), reviewer: OpenedReport.reviewer)
        // The folder the replies' own is in, in the library.
        try FileManager.default.createDirectory(
            at: drafts.folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        let journal = try Journal.inMemory(knowing: basketCase)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: basketCase,
            steps: [(.song, 10)], at: OpenedReport.monday)
        try journal.finish(session, at: OpenedReport.monday + 600, pausedSeconds: 0)
        report = try PracticeReport.make(from: journal, for: sam, in: OpenedReport.week)
    }

    /// The window on the report, `reviewer` writing the reply: its
    /// replies kept in `reviewer`'s own folder, a change kept once
    /// `waitingToKeep` ends. Unless a test says, that is a wait no test
    /// outlasts: a change is kept only as the test says (Keep What
    /// Waits, a send, Try Again), never by the clock as it runs.
    func model(
        reviewer: String = OpenedReport.reviewer,
        waitingToKeep: @escaping @Sendable () async throws -> Void = {
            try await Task.sleep(for: .seconds(3_600))
        }
    ) -> ReviewModel {
        ReviewModel(
            url: root, readReport: { [report] _ in report },
            drafts: ReplyDrafts(inLibrary: library, reviewer: reviewer),
            waitingToKeep: waitingToKeep)
    }

    /// A review window's replies to the report, each reviewer's kept in
    /// their own folder in the library.
    func replies() -> RepliesByReviewer {
        RepliesByReviewer(url: root, readReport: { [report] _ in report }, library: library)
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

    /// Lets no one read `copy` of the reply, kept, as when its owner or
    /// permissions change, or, `readable`, lets it be read again.
    func lockTheKeptReply(_ copy: ReplyDrafts.Copy = .sent, readable: Bool = false) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: readable ? 0o644 : 0],
            ofItemAtPath: file(of: copy).path(percentEncoded: false))
    }

    /// Lets nothing be added to, moved or removed from the folder the
    /// replies are kept in, as on a drive that is read-only, or,
    /// `writable`, lets it be again.
    func lockTheRepliesFolder(writable: Bool = false) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: writable ? 0o755 : 0o555],
            ofItemAtPath: drafts.folder.path(percentEncoded: false))
    }

    /// Unplugs the library's drive: the library, and every reply kept on
    /// it, is gone, and nothing can be made where it was.
    func unplugTheDrive() throws {
        try FileManager.default.moveItem(at: library, to: unplugged)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555], ofItemAtPath: volumes.path(percentEncoded: false))
    }

    /// Plugs the library's drive in again, as it was.
    func plugInTheDrive() throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: volumes.path(percentEncoded: false))
        try FileManager.default.moveItem(at: unplugged, to: library)
    }

    /// The comments a send of `draft` would carry.
    func comments(of draft: ReplyDraft) -> [PracticeReport.Comment] {
        draft.reply(to: report, by: "Ms. Lee", at: OpenedReport.monday).comments
    }
}
