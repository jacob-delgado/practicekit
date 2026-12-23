import Foundation

extension ReviewModel {
    /// This Mac's copy of the reply as last sent, which the report opened
    /// again goes on from, so a comment sent again keeps the identity it
    /// was sent with and comes in once. Moved by what reading and keeping
    /// it come to: each has an answer in every state, so none throws, and
    /// one that doesn't concern it leaves it as it is; which event
    /// follows which is the model's to get right. What the window says
    /// of it is ``problem``.
    public enum SentCopy: Equatable, Sendable {
        /// Not read yet: read as the report is, and never in a preview,
        /// which keeps no replies.
        case notReadYet
        /// Read as the window opened, or kept as sent since: blank when
        /// none was ever sent. The reply as written, read late, goes on
        /// from it.
        case kept(ReplyDraft)
        /// It may be there, but it couldn't be read, or seen, as with its
        /// drive unplugged: left as it is, read again by Try Again, and
        /// set aside, dated, before a reply sent is kept over it, unless
        /// it reads by then as a newer version's.
        case unreadable
        /// Damaged: the read set it aside at `keptAs`, so a reply sent is
        /// kept in its place.
        case damaged(keptAs: URL)
        /// Kept by a newer PracticeKit: left as it is, never kept over.
        case newerVersion
        /// The reply just sent couldn't be kept: Try Again keeps it as
        /// sent, not as written since.
        case notKept(ReplyDraft)
        /// The reply just sent couldn't be kept, as the copy before it,
        /// unreadable, couldn't be set aside first: Try Again sets that
        /// aside, then keeps the reply as sent, unless it reads by then
        /// as a newer version's.
        case notKeptOverUnreadable(ReplyDraft)
    }

    /// What went wrong keeping the reply as sent.
    public enum SentProblem: Equatable, Sendable {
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
}

/// What the sent copy is, said, and what goes on from it.
extension ReviewModel.SentCopy {
    /// What the window says of it, with what can be done; nil while
    /// there's nothing to say.
    public var problem: ReviewModel.SentProblem? {
        switch self {
        case .notReadYet, .kept: nil
        case .unreadable: .notRead
        case .damaged(let keptAs): .damaged(keptAs: keptAs)
        case .newerVersion: .newerVersion
        case .notKept(let sent), .notKeptOverUnreadable(let sent): .notKept(sent)
        }
    }

    /// Whether a read concerns it: only a copy not read yet, or one
    /// unreadable, which Try Again reads again. The window went on from
    /// any other, so a read would replace what it went on from.
    public var awaitsRead: Bool {
        switch self {
        case .notReadYet, .unreadable: true
        case .kept, .damaged, .newerVersion, .notKept, .notKeptOverUnreadable: false
        }
    }

    /// Whether a reply sent is kept only once the copy before it, which
    /// couldn't be read, is set aside, so it is never kept over unread.
    public var setsAsideBeforeKeeping: Bool {
        switch self {
        case .unreadable, .notKeptOverUnreadable: true
        case .notReadYet, .kept, .damaged, .newerVersion, .notKept: false
        }
    }

    /// Whether it is `draft`, kept or still to keep: the reply as written
    /// is the reply sent, so nothing written since is lost with the copy
    /// as written.
    public func holds(_ draft: ReplyDraft) -> Bool {
        switch self {
        case .kept(let sent), .notKept(let sent), .notKeptOverUnreadable(let sent): sent == draft
        case .notReadYet, .unreadable, .damaged, .newerVersion: false
        }
    }

    /// `written`, the reply as written before, read late, going on from
    /// this copy once it is read; as it is while nothing was read to go
    /// on from.
    public func goingOn(_ written: ReplyDraft) -> ReplyDraft {
        if case .kept(let sent) = self { written.goingOn(from: sent) } else { written }
    }
}

/// How the sent copy changes, as it is read and kept.
extension ReviewModel.SentCopy {
    /// The copy read, as `outcome` says: the reply kept, blank when none
    /// was sent, or why it couldn't be read; one damaged was set aside
    /// under a name in `folder`. Returns whether it took the read, which
    /// it does only while it ``awaitsRead``, so the reply as written goes
    /// on from a reply read only then.
    public mutating func read(
        _ outcome: Result<ReplyDraft, ReplyDrafts.Failure>, in folder: URL
    ) -> Bool {
        guard awaitsRead else { return false }
        self =
            switch outcome {
            case .success(let kept): .kept(kept)
            case .failure(.unreadable): .unreadable
            case .failure(.damaged(let name)): .damaged(keptAs: folder.appending(path: name))
            case .failure(.newerVersion): .newerVersion
            }
        return true
    }

    /// `sent` was kept: the report opened again goes on from it.
    public mutating func keptAsSent(_ sent: ReplyDraft) {
        self = .kept(sent)
    }

    /// The copy before couldn't be read as `sent` was to be kept over
    /// it, nor set aside, so `sent` wasn't kept: Try Again sets it aside
    /// first, unless it was read as a newer version's, which it still
    /// is, never moved.
    public mutating func foundUnreadable(keeping sent: ReplyDraft) {
        guard self != .newerVersion else { return }
        self = .notKeptOverUnreadable(sent)
    }

    /// `sent` couldn't be kept: Try Again keeps it as sent, setting
    /// aside first, as before, a copy before it that couldn't be read,
    /// which is harmless if that was set aside, or is gone. One read as
    /// a newer version's was gone by then, as the keep found.
    public mutating func couldNotKeep(_ sent: ReplyDraft) {
        self = setsAsideBeforeKeeping ? .notKeptOverUnreadable(sent) : .notKept(sent)
    }

    /// A reply sent wasn't kept over the copy before, as a newer
    /// PracticeKit kept that, found as it was set aside or kept over,
    /// and it is never moved nor kept over.
    public mutating func foundANewerVersion() {
        self = .newerVersion
    }
}
