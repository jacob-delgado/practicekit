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
    public enum Unreadable: Equatable, Sendable {
        /// What it says can't be understood, which a newer PracticeKit may.
        case notUnderstood
        /// Its file can't be opened at all.
        case notOpened
        /// Another version of PracticeKit made it, which this one can't
        /// read.
        case otherVersion(PracticeReport.OtherVersion)
    }

    /// Whether the report is read, and with it the reply written to it:
    /// the window's mode. Its copies of the reply have machines of their
    /// own beside it (``SentCopy``, ``WrittenHere``).
    public enum State {
        /// Until the report is read: the window keeps its size.
        case reading
        /// It couldn't be: the window says why and what to do.
        case unreadable(Unreadable)
        /// Read: its days, and the reply as written to it.
        case reviewing(PracticeReport, ReplyDraft)
    }

    /// The mode the window is in.
    public private(set) var state = State.reading
    /// This Mac's copy of the reply as last sent.
    private var sentCopy = SentCopy.notReadYet
    /// This Mac's copy of the reply as written here, over the one written
    /// before.
    private var writtenHere = WrittenHere.notReadYet
    /// The report's file, as it was opened.
    @ObservationIgnored public let url: URL
    @ObservationIgnored private let readReport: (URL) throws -> PracticeReport
    @ObservationIgnored private let drafts: ReplyDrafts?
    /// The wait before a change is kept.
    @ObservationIgnored private let waitingToKeep: @Sendable () async throws -> Void

    /// The report at `url`, read by `readReport`, its replies kept in
    /// `drafts`: none in a preview. A change is kept half a second after
    /// the last.
    public convenience init(
        url: URL, readReport: @escaping (URL) throws -> PracticeReport, drafts: ReplyDrafts?
    ) {
        self.init(
            url: url, readReport: readReport, drafts: drafts,
            waitingToKeep: { try await Task.sleep(for: .milliseconds(500)) })
    }

    /// The report at `url`, read by `readReport`, its replies kept in
    /// `drafts`, a change kept once `waitingToKeep` ends after the last:
    /// the clock's half second, or a wait a test ends.
    package init(
        url: URL, readReport: @escaping (URL) throws -> PracticeReport, drafts: ReplyDrafts?,
        waitingToKeep: @escaping @Sendable () async throws -> Void
    ) {
        self.url = url
        self.readReport = readReport
        self.drafts = drafts
        self.waitingToKeep = waitingToKeep
    }

    /// What went wrong with this Mac's copy of the reply as sent: the one
    /// sent before couldn't be gone on from, or the one just sent
    /// couldn't be kept.
    public var sentProblem: SentProblem? { sentCopy.problem }

    /// Whether the reply as written is kept.
    public var writtenKeeping: WrittenKeeping { writtenHere.keeping }

    /// The reply as written before, when it couldn't be gone on from.
    public var writtenProblem: WrittenProblem? { writtenHere.problem }

    /// The reply's identity, once the report is read; nil in a preview,
    /// which keeps no replies.
    public var replyID: ReplyID? {
        guard let report, let drafts else { return nil }
        return ReplyID(report: report.id, reviewer: drafts.reviewer)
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
    /// reply as written since that couldn't be kept, or that waits to be
    /// kept over a newer version's copy, which its keep won't keep over.
    private func lost(ifNow leaving: String) -> String? {
        guard let report else { return nil }
        let name = report.personName
        var lost: [String] = []
        if case .notKept = sentCopy.problem {
            lost.append(
                "Your reply to \(name)'s report was sent, but this Mac couldn't keep its copy to "
                    + "go on from. If \(leaving) now, comments you send \(name) next may show up "
                    + "twice for \(name).")
        }
        // Written as sent, nothing written is lost: the reply sent holds
        // it, kept, or said in the sentence before.
        if writtenHere.losesWhatsWritten, !sentCopy.holds(draft) {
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
            readSent(of: report)
        } catch let otherVersion as PracticeReport.OtherVersion {
            state = .unreadable(.otherVersion(otherVersion))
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
        guard writtenHere.keeping == .waiting else { return }
        keepWritten()
    }

    /// Tries again what went wrong keeping the reply, or reading it: each
    /// copy is read again only while it awaits a read, so the reply as
    /// written before is never read over what's written here. The reply
    /// as written is kept once at most: if it couldn't be, or if it went
    /// on from the sent copy just read and its copy keeps a change the
    /// person didn't make.
    public func retry() {
        guard case .reviewing(let report, _) = state else { return }
        readWritten(of: report)
        let wentOnFromSent = retrySent(of: report)
        if (wentOnFromSent && writtenHere.keepsAChangeUnasked) || writtenHere.keeping == .notKept {
            keepWritten()
        }
    }

    /// Tries again what went wrong with the sent copy: keeps the reply
    /// sent that couldn't be, or reads the copy again while it awaits a
    /// read. Returns whether the reply as written went on from it.
    private func retrySent(of report: PracticeReport) -> Bool {
        switch sentCopy {
        case .notKept(let sent), .notKeptOverUnreadable(let sent):
            keep(sent, of: report)
            return false
        case .notReadYet, .kept, .unreadable, .damaged, .newerVersion:
            return readSent(of: report)
        }
    }

    /// Goes on from the reply to `report` sent before, if one was, with
    /// whatever was written while it couldn't be read, or kept as written
    /// since: only while the sent copy awaits a read, as its machine says.
    /// Returns whether the reply as written went on from it.
    @discardableResult
    private func readSent(of report: PracticeReport) -> Bool {
        guard let drafts, sentCopy.awaitsRead else { return false }
        let read = Result { () throws(ReplyDrafts.Failure) in try drafts.draft(for: report) }
        guard sentCopy.read(read, in: drafts.folder), case .success(let kept) = read else {
            return false
        }
        replaceDraft(draft.goingOn(from: kept))
        return true
    }

    /// Goes on from the reply to `report` as written before, if one was
    /// kept, and from the reply sent, if it was read: only while the copy
    /// written here awaits a read, as its machine says, so what's written
    /// here is never replaced. One that can't be gone on from is said
    /// (`writtenProblem`): one unread, or kept by a newer version, is left
    /// as it is, and one damaged was set aside by the read; the window
    /// goes on from the reply sent.
    private func readWritten(of report: PracticeReport) {
        guard let drafts, writtenHere.awaitsRead else { return }
        let read = Result { () throws(ReplyDrafts.Failure) in try drafts.written(for: report) }
        guard writtenHere.read(read, in: drafts.folder), case .success(let written?) = read else {
            return
        }
        replaceDraft(sentCopy.goingOn(written))
    }

    /// Keeps `sent`, to go on from when `report` opens again, setting
    /// aside first the one kept before if it couldn't be read; never over
    /// one a newer version kept, found as it is set aside or kept, nor
    /// over one found unreadable, which Try Again sets aside first.
    private func keep(_ sent: ReplyDraft, of report: PracticeReport) {
        guard let drafts else { return }
        if sentCopy.setsAsideBeforeKeeping {
            do {
                _ = try drafts.setAside(.sent, of: report)
            } catch .newerVersion {
                sentCopy.foundANewerVersion()
                return
            } catch {
                sentCopy.foundUnreadable(keeping: sent)
                return
            }
        }
        do {
            try drafts.keep(sent, for: report)
            sentCopy.keptAsSent(sent)
        } catch ReplyDrafts.Failure.newerVersion {
            sentCopy.foundANewerVersion()
        } catch ReplyDrafts.Failure.unreadable {
            sentCopy.foundUnreadable(keeping: sent)
        } catch {
            sentCopy.couldNotKeep(sent)
        }
    }

    /// The reply as written, in place of what is, not kept as a change.
    private func replaceDraft(_ draft: ReplyDraft) {
        guard case .reviewing(let report, _) = state else { return }
        state = .reviewing(report, draft)
    }

    /// Keeps the reply as written once its wait ends after the last
    /// change, half a second.
    private func keepWrittenSoon() {
        guard drafts != nil else { return }
        let keep = Task { [weak self, waitingToKeep] in
            do {
                try await waitingToKeep()
            } catch {
                return  // Called off: a later change waits again, or all was kept.
            }
            // Called off as the wait ended, its wake already queued.
            guard !Task.isCancelled else { return }
            self?.keepWritten()
        }
        writtenHere.changed(keptBy: keep)?.cancel()
    }

    /// Keeps the reply as written, to go on from when the report opens
    /// again, setting aside first, dated, the one written before if it
    /// couldn't be read; never over one a newer version kept, found as it
    /// is set aside or kept, nor over one found unreadable, which Try
    /// Again sets aside first.
    private func keepWritten() {
        guard case .reviewing(let report, let draft) = state, let drafts else { return }
        do {
            if writtenHere.setsAsideBeforeKeeping { _ = try drafts.setAside(.written, of: report) }
            try drafts.keepWritten(draft, for: report)
            writtenHere.keepSucceeded()?.cancel()
        } catch ReplyDrafts.Failure.newerVersion {
            writtenHere.foundANewerVersion()?.cancel()
        } catch ReplyDrafts.Failure.unreadable {
            writtenHere.foundUnreadable()?.cancel()
        } catch {
            writtenHere.keepFailed()?.cancel()
        }
    }
}
