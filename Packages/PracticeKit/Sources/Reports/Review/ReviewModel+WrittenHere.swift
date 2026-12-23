import Foundation

extension ReviewModel {
    /// This Mac's copy of the reply as written here, kept half a second
    /// after each change, as a Mac app keeps a draft, over the one
    /// written before, as the window found it. Moved by what reading it,
    /// a change and keeping it come to: each has an answer in every
    /// state, so none throws, and one that doesn't concern it leaves it
    /// as it is; which event follows which is the model's to get right.
    /// What the window says of it is ``keeping`` and ``problem``.
    public enum WrittenHere: Equatable, Sendable {
        /// The one written before not read yet: read as the report is,
        /// and never in a preview, which keeps no replies.
        case notReadYet
        /// Nothing written here yet over the one written before, which
        /// couldn't be read: it's left as it is, and Try Again reads it
        /// again.
        case unreadable
        /// A change waits its half second, for `keep` to keep it over the
        /// one written before, which couldn't be read: that's set aside,
        /// dated, first, unless it reads by then as a newer version's.
        case waitingOverUnreadable(keep: Task<Void, Never>)
        /// What's written here couldn't be kept over the one written
        /// before, which couldn't be read: Try Again sets that aside,
        /// dated, if it's still there and not a newer version's, then
        /// keeps this.
        case notKeptOverUnreadable
        /// Kept as it is written, over the one written before, of which
        /// `over` says what's said: closing the window loses nothing.
        case kept(over: Before)
        /// A change waits its half second, for `keep` to keep it, so
        /// typing writes once a pause, not on every key; `over` says
        /// what's said of the one written before.
        case waiting(keep: Task<Void, Never>, over: Before)
        /// It couldn't be kept: closing the window would lose what was
        /// written since it last was; `over` says what's said of the one
        /// written before.
        case notKept(over: Before)

        /// What's said of the reply written before, other than one that
        /// couldn't be read, until the window closes.
        public enum Before: Equatable, Sendable {
            /// Nothing to say: it was gone on from, none was written, or
            /// it was set aside, unread, as what's written here was kept.
            case nothingToSay
            /// Damaged: the read set it aside at `keptAs`.
            case damaged(keptAs: URL)
            /// Kept by a newer PracticeKit: left as it is, for that
            /// version to go on from, and never kept over while it's
            /// there, so what's written here can't be kept.
            case newerVersion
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
                "This Mac couldn't read its copy of the reply you may have been writing to "
                    + "\(name). If there is one, it's kept beside what you write here."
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

    /// Whether the reply as written here is kept, as the window and Quit
    /// say it: worked out from ``WrittenHere``'s `keeping`, not a machine
    /// of its own, so a new mode of the copy written here is a case on
    /// `WrittenHere`.
    public enum WrittenKeeping: Equatable, Sendable {
        /// Kept as it is written: closing the window loses nothing.
        case kept
        /// A change waits its half second to be kept, so typing writes
        /// once a pause, not on every key.
        case waiting
        /// It couldn't be kept: closing the window would lose what was
        /// written since it last was.
        case notKept
    }
}

extension ReviewModel.WrittenKeeping {
    /// What went wrong keeping the reply written to `name`, said plainly;
    /// nil while nothing did.
    public func sentence(writtenTo name: String) -> String? {
        guard self == .notKept else { return nil }
        return "This Mac couldn't keep your reply to \(name) as you wrote it, to go on from "
            + "when you open \(name)'s report again."
    }
}

/// What the copy written here is, said, and how it is kept.
extension ReviewModel.WrittenHere {
    /// Whether what's written here is kept, waits to be, or couldn't be.
    public var keeping: ReviewModel.WrittenKeeping {
        switch self {
        case .notReadYet, .unreadable, .kept: .kept
        case .waitingOverUnreadable, .waiting: .waiting
        case .notKeptOverUnreadable, .notKept: .notKept
        }
    }

    /// Whether leaving now would lose what's written here: it couldn't
    /// be kept, or a change waits over a newer version's copy, which the
    /// keep it waits for won't keep over. Closing asks before its keep
    /// is tried.
    public var losesWhatsWritten: Bool {
        switch self {
        case .notKeptOverUnreadable, .notKept: true
        case .waiting(_, let before): before == .newerVersion
        case .notReadYet, .unreadable, .waitingOverUnreadable, .kept: false
        }
    }

    /// What the window says of the one written before, with what can be
    /// done; nil while there's nothing to say.
    public var problem: ReviewModel.WrittenProblem? {
        switch self {
        case .notReadYet: nil
        case .unreadable, .waitingOverUnreadable, .notKeptOverUnreadable: .notRead
        case .kept(let before), .waiting(_, let before), .notKept(let before):
            switch before {
            case .nothingToSay: nil
            case .damaged(let keptAs): .damaged(keptAs: keptAs)
            case .newerVersion: .newerVersion
            }
        }
    }

    /// Whether a read concerns it: only one not read yet, or one
    /// unreadable with nothing written over it, which Try Again reads
    /// again. Any other has what's written here to keep, which a read
    /// would replace.
    public var awaitsRead: Bool {
        switch self {
        case .notReadYet, .unreadable: true
        case .waitingOverUnreadable, .notKeptOverUnreadable, .kept, .waiting, .notKept: false
        }
    }

    /// Whether what's written here is kept only once the one written
    /// before, which couldn't be read, is set aside, dated, so it is
    /// never kept over unread.
    public var setsAsideBeforeKeeping: Bool {
        switch self {
        case .unreadable, .waitingOverUnreadable, .notKeptOverUnreadable: true
        case .notReadYet, .kept, .waiting, .notKept: false
        }
    }

    /// Whether Try Again keeps at once the reply as written gone on from
    /// the sent copy it read, a change the person didn't make: not over
    /// one written before that couldn't be read, which that keep would
    /// set aside unasked, nor over one a newer PracticeKit kept, which is
    /// never kept over. A change the person made over one unread is kept
    /// all the same: its keep waits, or Try Again keeps one that
    /// couldn't be.
    public var keepsAChangeUnasked: Bool {
        switch self {
        case .unreadable, .waitingOverUnreadable, .notKeptOverUnreadable: false
        case .notReadYet: true
        case .kept(let before), .waiting(_, let before), .notKept(let before):
            before != .newerVersion
        }
    }

    /// What's said of the one written before once what's written here
    /// is kept: one that couldn't be read is set aside by then.
    private var before: Before {
        switch self {
        case .notReadYet, .unreadable, .waitingOverUnreadable, .notKeptOverUnreadable:
            .nothingToSay
        case .kept(let before), .waiting(_, let before), .notKept(let before): before
        }
    }

    /// What's said of the one written before once a keep got past its
    /// read: a newer version's was gone, or the keep would have found it.
    private var beforeOnceKeptPast: Before {
        before == .newerVersion ? .nothingToSay : before
    }

    /// The keep waiting its half second, if one is.
    private var keepWaiting: Task<Void, Never>? {
        switch self {
        case .waitingOverUnreadable(let keep), .waiting(let keep, _): keep
        case .notReadYet, .unreadable, .notKeptOverUnreadable, .kept, .notKept: nil
        }
    }
}

/// How the copy written here changes, as the one before is read, and
/// what's written here changes and is kept.
extension ReviewModel.WrittenHere {
    /// The reply written before, read, as `outcome` says: the reply
    /// kept, nil when none was, or why it couldn't be read; one damaged
    /// was set aside under a name in `folder`. Returns whether it took
    /// the read, which it does only while it ``awaitsRead``, so what's
    /// written here is replaced by a reply read only then.
    public mutating func read(
        _ outcome: Result<ReplyDraft?, ReplyDrafts.Failure>, in folder: URL
    ) -> Bool {
        guard awaitsRead else { return false }
        self =
            switch outcome {
            case .success: .kept(over: .nothingToSay)
            case .failure(.unreadable): .unreadable
            case .failure(.damaged(let name)):
                .kept(over: .damaged(keptAs: folder.appending(path: name)))
            case .failure(.newerVersion): .kept(over: .newerVersion)
            }
        return true
    }

    /// A change written here, which `keep` keeps half a second on: it
    /// waits, over the one written before as it was. Returns the keep it
    /// replaces, for the caller to cancel, so typing keeps once a pause.
    public mutating func changed(keptBy keep: Task<Void, Never>) -> Task<Void, Never>? {
        let replaced = keepWaiting
        self =
            setsAsideBeforeKeeping
            ? .waitingOverUnreadable(keep: keep) : .waiting(keep: keep, over: before)
        return replaced
    }

    /// What's written here was kept, the one written before set aside
    /// first if it couldn't be read, and a newer version's gone, as the
    /// keep found. Returns the keep that waited, if one did, for the
    /// caller to cancel: what it would keep is kept.
    public mutating func keepSucceeded() -> Task<Void, Never>? {
        let waited = keepWaiting
        self = .kept(over: beforeOnceKeptPast)
        return waited
    }

    /// A keep found the one written before kept by a newer PracticeKit,
    /// one that couldn't be read among them, and left it as it is, never
    /// kept over: said, and what's written here not kept. Returns the
    /// keep that waited, if one did, for the caller to cancel.
    public mutating func foundANewerVersion() -> Task<Void, Never>? {
        let waited = keepWaiting
        self = .notKept(over: .newerVersion)
        return waited
    }

    /// A keep found the one written before can't be read, though the
    /// window may have read it, so what's written here wasn't kept over
    /// it: the next keep sets it aside, dated, first, unless it was read
    /// as a newer version's, which it still is, never moved. Returns the
    /// keep that waited, if one did, for the caller to cancel.
    public mutating func foundUnreadable() -> Task<Void, Never>? {
        let waited = keepWaiting
        self = before == .newerVersion ? .notKept(over: .newerVersion) : .notKeptOverUnreadable
        return waited
    }

    /// What's written here couldn't be kept, nor the one written before
    /// set aside if it couldn't be read; a newer version's was gone, as
    /// the keep found. Returns the keep that waited, if one did, for the
    /// caller to cancel: Try Again keeps it.
    public mutating func keepFailed() -> Task<Void, Never>? {
        let waited = keepWaiting
        self = setsAsideBeforeKeeping ? .notKeptOverUnreadable : .notKept(over: beforeOnceKeptPast)
        return waited
    }
}
