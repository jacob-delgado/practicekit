import Foundation
import Observation

/// A report opened for review, and the reply written to it (docs/design.md,
/// *Reports*): read once as the window opens, then reviewed with the
/// reply as written, which goes on from the one sent before, and is kept
/// as it is written, as a Mac app keeps a draft.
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

    /// Why the reply as written before can't be gone on from: it is said,
    /// never lost without a word.
    public enum WrittenProblem: Equatable, Sendable {
        /// It couldn't be read, or whether there is one: left as it is,
        /// to try again, and set aside, dated, before what is written
        /// here is kept over it.
        case notRead
        /// It was damaged, and was set aside at `keptAs`.
        case damaged(keptAs: URL)
        /// A newer PracticeKit kept it: left as it is, for that version
        /// to go on from, and never kept over, so what is written here
        /// can't be kept.
        case newerVersion

        /// What went wrong, and what it means, said plainly, of the reply
        /// written to `name`.
        public func sentence(writtenTo name: String) -> String {
            let copy = "This Mac's copy of the reply you were writing to \(name)"
            return switch self {
            case .notRead:
                "This Mac couldn't read the reply you may have been writing to \(name) before, "
                    + "so none is shown. If there is one, it's kept beside what you write here."
            case .damaged:
                "\(copy) is damaged, so it isn't shown. The damaged copy is kept, set aside."
            case .newerVersion:
                "\(copy) was kept by a newer PracticeKit, so it isn't shown, and what you write "
                    + "here can't be kept. Update PracticeKit to go on from it."
            }
        }

        /// Whether trying again could put it right.
        public var canTryAgain: Bool { self == .notRead }
    }

    /// Where the reply as written stands on this Mac.
    public enum WrittenCopy: Equatable, Sendable {
        /// Kept as it is written: closing the window loses nothing.
        case kept
        /// A change waits its half second to be kept, so typing writes
        /// once a pause, not on every key.
        case waiting
        /// It couldn't be kept: closing the window would lose what was
        /// written since it last was.
        case notKept
    }

    /// The mode the window is in.
    public private(set) var state = State.reading
    /// The reply kept from an earlier send that couldn't be read, or the
    /// one just sent that couldn't be kept.
    public private(set) var draftProblem: DraftProblem?
    /// Whether the reply as written is kept.
    public private(set) var writtenCopy = WrittenCopy.kept
    /// The reply as written before, when it couldn't be gone on from.
    public private(set) var writtenProblem: WrittenProblem?
    /// Whether the reply kept as last sent is there and couldn't be read:
    /// one kept next sets it aside first, never replacing it unread.
    @ObservationIgnored private var isSentCopyUnread = false
    /// The reply as last sent, once read: a reply as written read late
    /// goes on from it.
    @ObservationIgnored private var sentCopy: ReplyDraft?
    /// The change waiting its half second to be kept.
    @ObservationIgnored private var pendingKeep: Task<Void, Never>?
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
    /// identity however often it is sent. Written only while reviewing,
    /// and kept half a second after the last change.
    public var draft: ReplyDraft {
        get {
            if case .reviewing(_, let draft) = state { draft } else { ReplyDraft() }
        }
        set {
            guard case .reviewing(let report, _) = state else { return }
            state = .reviewing(report, newValue)
            keepWrittenSoon()
        }
    }

    /// What quitting now would lose of the reply, said for Quit's
    /// question; nil with nothing to lose.
    public var lostAtQuit: String? { lost(ifNow: "you quit") }

    /// What closing the window now would lose of the reply, said in the
    /// question it asks first; nil with nothing to lose.
    public var lostOnClosing: String? { lost(ifNow: "you close this window") }

    /// What leaving `ifNow`, "you quit", would lose: a reply sent that
    /// couldn't be kept, whose next send would then arrive twice, and the
    /// reply as written since that couldn't be kept.
    private func lost(ifNow leaving: String) -> String? {
        guard let report else { return nil }
        let name = report.personName
        var lost: [String] = []
        if case .notKept = draftProblem {
            lost.append(
                "Your reply to \(name)'s report was sent, but this Mac couldn't keep its copy to "
                    + "go on from. If \(leaving) now, comments you send \(name) next may show up "
                    + "twice for \(name).")
        }
        // Written as sent, the sentence before says it all.
        if writtenCopy == .notKept, draftProblem != .notKept(draft) {
            lost.append(
                "This Mac couldn't keep your reply to \(name)'s report as you wrote it. If "
                    + "\(leaving) now, what you wrote since it was last kept is lost.")
        }
        return lost.isEmpty ? nil : lost.joined(separator: " ")
    }

    /// Reads the report, then the reply as written to it before, if one
    /// was, going on from the reply sent: once, as the window opens, so
    /// its showing again never replaces what is being written.
    public func read() {
        guard case .reading = state else { return }
        do {
            let report = try readReport(url)
            state = .reviewing(report, ReplyDraft())
            readWritten(of: report)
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
        keep(draft, of: report)
        keepWritten()
    }

    /// Keeps the reply as written now, if a change waits its half second:
    /// the window is closing, or the app quitting.
    public func keepWhatWaits() {
        guard pendingKeep != nil else { return }
        keepWritten()
    }

    /// Tries again what went wrong keeping the reply, or reading it: the
    /// reply as written before is read again only while nothing has been
    /// written here, which it would replace.
    public func retry() {
        guard case .reviewing(let report, _) = state else { return }
        if writtenProblem == .notRead, writtenCopy == .kept { readWritten(of: report) }
        switch draftProblem {
        case .notRead:
            readDraft(of: report)
            if draftProblem == nil, writtenProblem != .notRead, writtenProblem != .newerVersion {
                keepWritten()
            }
        case .notKept(let sent): keep(sent, of: report)
        case .damaged, .newerVersion, nil: break
        }
        if writtenCopy == .notKept { keepWritten() }
    }

    /// Goes on from the reply to `report` sent before, if one was, with
    /// whatever was written while it couldn't be read, or kept as written
    /// since.
    private func readDraft(of report: PracticeReport) {
        guard let drafts else { return }
        do {
            let kept = try drafts.draft(for: report)
            sentCopy = kept
            replaceDraft(draft.goingOn(from: kept))
            isSentCopyUnread = false
            draftProblem = nil
        } catch {
            // One damaged was set aside by the read, and one a newer
            // version kept is never kept over: only one unread is set
            // aside before a reply sent is kept.
            isSentCopyUnread = error == .unreadable
            switch error {
            case .unreadable:
                draftProblem = .notRead
            case .damaged(let name):
                draftProblem = .damaged(keptAs: drafts.folder.appending(path: name))
            case .newerVersion: draftProblem = .newerVersion
            }
        }
    }

    /// Goes on from the reply to `report` as written before, if one was
    /// kept, and from the reply sent, if it was read. One that can't be
    /// gone on from is said (`writtenProblem`): one unread, or kept by a
    /// newer version, is left as it is, and one damaged was set aside by
    /// the read; the window goes on from the reply sent.
    private func readWritten(of report: PracticeReport) {
        guard let drafts else { return }
        do {
            if let written = try drafts.written(for: report) {
                replaceDraft(sentCopy.map(written.goingOn(from:)) ?? written)
            }
            writtenProblem = nil
        } catch {
            writtenProblem =
                switch error {
                case .unreadable: .notRead
                case .damaged(let name): .damaged(keptAs: drafts.folder.appending(path: name))
                case .newerVersion: .newerVersion
                }
        }
    }

    /// Keeps `draft` as sent, to go on from when `report` opens again,
    /// setting aside first the one kept before if it couldn't be read.
    private func keep(_ draft: ReplyDraft, of report: PracticeReport) {
        guard let drafts else { return }
        do {
            if isSentCopyUnread {
                _ = try drafts.setAside(.sent, of: report)
                isSentCopyUnread = false
            }
            try drafts.keep(draft, for: report)
            draftProblem = nil
        } catch ReplyDrafts.Failure.newerVersion {
            draftProblem = .newerVersion
        } catch {
            draftProblem = .notKept(draft)
        }
    }

    /// The reply as written, in place of what is, not kept as a change.
    private func replaceDraft(_ draft: ReplyDraft) {
        guard case .reviewing(let report, _) = state else { return }
        state = .reviewing(report, draft)
    }

    /// Keeps the reply as written half a second after the last change.
    private func keepWrittenSoon() {
        guard drafts != nil else { return }
        pendingKeep?.cancel()
        writtenCopy = .waiting
        pendingKeep = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.keepWritten()
        }
    }

    /// Keeps the reply as written, to go on from when the report opens
    /// again, setting aside first, dated, the one written before if it
    /// couldn't be read; never over one a newer version kept.
    private func keepWritten() {
        pendingKeep?.cancel()
        pendingKeep = nil
        guard case .reviewing(let report, let draft) = state, let drafts else { return }
        do {
            if writtenProblem == .notRead { _ = try drafts.setAside(.written, of: report) }
            try drafts.keepWritten(draft, for: report)
            if writtenProblem == .notRead { writtenProblem = nil }
            writtenCopy = .kept
        } catch {
            writtenCopy = .notKept
        }
    }
}

extension ReviewModel.WrittenCopy {
    /// What went wrong keeping the reply written to `name`, said plainly;
    /// nil while nothing did.
    public func sentence(writtenTo name: String) -> String? {
        guard self == .notKept else { return nil }
        return "This Mac couldn't keep your reply to \(name) as you wrote it, to go on from "
            + "when you open \(name)'s report again."
    }
}
