import Foundation
import Observation

/// A report opened for review, and the reply written to it (docs/design.md,
/// *Reports*): read once as the window opens, then reviewed with the
/// reply as written, which goes on from the one sent before.
@MainActor
@Observable
public final class ReviewModel {
    /// Why a report couldn't be read.
    public enum Unreadable: Sendable {
        /// What it says can't be understood, which a newer PracticeKit may.
        case notUnderstood
        /// Its file can't be opened at all.
        case notOpened
    }

    /// The window's one mode.
    public enum State {
        /// Until the report is read: the window keeps its size.
        case reading
        /// It couldn't be: the window says why and what to do.
        case unreadable(Unreadable)
        /// Read: its days, and the reply as written to it.
        case reviewing(PracticeReport, ReplyDraft)
    }

    /// What went wrong keeping the reply as sent.
    public enum DraftProblem: Equatable, Sendable {
        /// The reply sent before couldn't be read: a comment sent again
        /// would come in twice.
        case notRead
        /// The reply sent before was damaged, and was set aside at
        /// `keptAs`: a comment sent again would come in twice, however
        /// often it is tried.
        case damaged(keptAs: URL)
        /// The reply sent before was kept by a newer PracticeKit, and is
        /// left as it is, never kept over: a comment sent again from here
        /// would come in twice.
        case newerVersion
        /// The reply just sent, `sent`, couldn't be kept for the report
        /// opened again.
        case notKept(ReplyDraft)

        /// What went wrong, and what it means, said plainly, of the reply
        /// sent to `name`: this Mac's copy is what went wrong, never the
        /// reply `name` has.
        public func sentence(sentTo name: String) -> String {
            let unaffected =
                "The reply \(name) has isn't affected, but comments you send again may show up "
                + "twice for \(name)."
            let copy = "This Mac's copy of the reply you sent \(name) before"
            return switch self {
            case .notRead:
                "This Mac couldn't read its copy of the reply you sent \(name) before. \(unaffected)"
            case .damaged:
                "\(copy) is damaged. \(unaffected) The damaged copy is kept, set aside."
            case .newerVersion:
                "\(copy) was kept by a newer PracticeKit, so it can't be changed here. "
                    + "\(unaffected) Update PracticeKit to go on from it."
            case .notKept:
                "Your reply was sent, but this Mac couldn't keep its copy to go on from when you "
                    + "open \(name)'s report again."
            }
        }

        /// Whether trying again could put it right.
        public var canTryAgain: Bool {
            switch self {
            case .notRead, .notKept: true
            case .damaged, .newerVersion: false
            }
        }
    }

    /// The mode the window is in.
    public private(set) var state = State.reading
    /// The reply kept from an earlier send that couldn't be read, or the
    /// one just sent that couldn't be kept.
    public private(set) var draftProblem: DraftProblem?
    /// The reply as last sent, or as kept from a send before: what is
    /// written beyond it isn't sent.
    private var sent = ReplyDraft()
    @ObservationIgnored private let url: URL
    @ObservationIgnored private let readReport: (URL) throws -> PracticeReport
    @ObservationIgnored private let drafts: ReplyDrafts?

    /// The report at `url`, read by `readReport`, its replies kept in
    /// `drafts`: none in a preview.
    public init(
        url: URL, readReport: @escaping (URL) throws -> PracticeReport, drafts: ReplyDrafts?
    ) {
        self.url = url
        self.readReport = readReport
        self.drafts = drafts
    }

    /// The report under review, once read.
    public var report: PracticeReport? {
        if case .reviewing(let report, _) = state { report } else { nil }
    }

    /// The reply as written: comments, goals and marks, each keeping its
    /// identity however often it is sent. Written only while reviewing.
    public var draft: ReplyDraft {
        get {
            if case .reviewing(_, let draft) = state { draft } else { ReplyDraft() }
        }
        set {
            guard case .reviewing(let report, _) = state else { return }
            state = .reviewing(report, newValue)
        }
    }

    /// What quitting now would lose of the reply, said for Quit's
    /// question: one sent that couldn't be kept, whose next send would
    /// then arrive twice, and what is written and not sent. Nil with
    /// nothing to lose.
    public var lostAtQuit: String? {
        guard let report else { return nil }
        let name = report.personName
        var lost: [String] = []
        if case .notKept = draftProblem {
            lost.append(
                "Your reply to \(name)'s report was sent, but this Mac couldn't keep its copy to "
                    + "go on from. If you quit now, comments you send \(name) next may show up "
                    + "twice for \(name).")
        }
        if draft != sent {
            lost.append(
                sent == ReplyDraft()
                    ? "Your reply to \(name)'s report isn't sent. If you quit now, what you "
                        + "wrote is lost."
                    : "Your latest changes to your reply to \(name)'s report aren't sent. If "
                        + "you quit now, they're lost.")
        }
        return lost.isEmpty ? nil : lost.joined(separator: " ")
    }

    /// Reads the report, then the reply sent to it before, if one was:
    /// once, as the window opens, so its showing again never replaces
    /// what is being written.
    public func read() {
        guard case .reading = state else { return }
        do {
            let report = try readReport(url)
            state = .reviewing(report, ReplyDraft())
            readDraft(of: report)
        } catch {
            state = .unreadable(error is DecodingError ? .notUnderstood : .notOpened)
        }
    }

    /// Saves the reply as written, signed by `reviewer`, at `file`, then
    /// keeps it to go on from when the report opens again.
    public func send(by reviewer: String, to file: URL) throws {
        guard case .reviewing(let report, let draft) = state else { return }
        try draft.reply(to: report, by: reviewer).write(to: file)
        sent = draft
        keep(draft, of: report)
    }

    /// Tries again what went wrong keeping the reply.
    public func retry() {
        guard case .reviewing(let report, _) = state, let draftProblem else { return }
        switch draftProblem {
        case .notRead: readDraft(of: report)
        case .damaged, .newerVersion: break
        case .notKept(let sent): keep(sent, of: report)
        }
    }

    /// Goes on from the reply to `report` sent before, if one was, with
    /// whatever was written while it couldn't be read.
    private func readDraft(of report: PracticeReport) {
        guard let drafts else { return }
        do {
            let kept = try drafts.draft(for: report)
            draft = draft.goingOn(from: kept)
            sent = kept
            draftProblem = nil
        } catch {
            switch error {
            case .unreadable: draftProblem = .notRead
            case .damaged(let name):
                draftProblem = .damaged(keptAs: drafts.folder.appending(path: name))
            case .newerVersion: draftProblem = .newerVersion
            }
        }
    }

    /// Keeps `draft` as sent, to go on from when `report` opens again.
    private func keep(_ draft: ReplyDraft, of report: PracticeReport) {
        guard let drafts else { return }
        do {
            try drafts.keep(draft, for: report)
            draftProblem = nil
        } catch ReplyDrafts.Failure.newerVersion {
            draftProblem = .newerVersion
        } catch {
            draftProblem = .notKept(draft)
        }
    }
}
