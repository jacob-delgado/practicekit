import Foundation

/// What couldn't be done, and how it is said: the sentence, its advice,
/// and whose it was.
extension LibraryProblems {
    /// Something that couldn't be done, named for the person.
    public struct Problem: Hashable {
        enum Kind: Hashable {
            case notSaved, notRead, songFileNotRead, notListed, other
            /// A save put right again as the library next opens.
            case notTidied
            /// A change to a song file that couldn't be read first.
            case songFileNotReadToChange
            /// A change refused over a song file that couldn't be read.
            case refused(SongFileReads.RefusedChange)
        }

        let kind: Kind
        let what: String
        /// What a save sets, when a later save of it replaces this one.
        var subject: AnyHashable?
        /// Whose work it was, nil for the library's, which is everyone's:
        /// another person's work of the same never replaces it.
        var owner: Owner?

        /// `what` couldn't be saved: "your goal", "the card's review".
        public static func notSaved(_ what: String) -> Problem {
            Problem(kind: .notSaved, what: what)
        }

        /// `what`, a value of `subject`, couldn't be saved: "the change to
        /// your goal" of that goal. A later save of the same subject
        /// replaces this one, so trying again never undoes a newer change.
        public static func notSaved(_ what: String, of subject: some Hashable) -> Problem {
            Problem(kind: .notSaved, what: what, subject: AnyHashable(subject))
        }

        /// `what`, put right as the library opens, couldn't be saved: "the
        /// session left open when PracticeKit last quit". The next opening
        /// puts it right again, so quitting loses nothing.
        public static func notTidied(_ what: String) -> Problem {
            Problem(kind: .notTidied, what: what)
        }

        /// `what` couldn't be read: "today's goals", "this week".
        public static func notRead(_ what: String) -> Problem {
            Problem(kind: .notRead, what: what)
        }

        /// `what`, one of a song's files, `file`, couldn't be read:
        /// "Harbor Road's sections".
        static func songFileNotRead(_ what: String, file: URL) -> Problem {
            Problem(kind: .songFileNotRead, what: what, subject: AnyHashable(file))
        }

        /// `what`, one of a song's files, `file`, couldn't be read to change
        /// it: "Harbor Road's key". Another screen's read of the file
        /// doesn't stand in for it, as Try Again also makes the change.
        static func songFileNotReadToChange(_ what: String, file: URL) -> Problem {
            Problem(kind: .songFileNotReadToChange, what: what, subject: AnyHashable(file))
        }

        /// The library's songs couldn't be listed by `reader`, a window's
        /// list: each window's is tried again.
        public static func songsNotListed(by reader: some Hashable) -> Problem {
            Problem(kind: .notListed, what: "your songs", subject: AnyHashable(reader))
        }

        /// `action` couldn't be done: "remove your goal".
        public static func couldNot(_ action: String) -> Problem {
            Problem(kind: .other, what: action)
        }

        /// `action`, done with `subject`, couldn't be done: "set Harbor
        /// Road's tuning" from transpose.txt. A later attempt of the same
        /// replaces this one, so work done each time a song opens is said
        /// once, and no more once it works.
        public static func couldNot(_ action: String, of subject: some Hashable) -> Problem {
            Problem(kind: .other, what: action, subject: AnyHashable(subject))
        }

        /// Whether a later attempt stands in for this one. A read reads
        /// afresh, and a save of a subject sets it anew, so only the latest
        /// counts; any other save carries what was done at its moment (a
        /// rep, an answer), so every one is kept.
        var isReplacedByLater: Bool {
            kind == .notRead || kind == .notListed || subject != nil
        }

        /// The song file it couldn't read, or wouldn't save over.
        var songFile: URL? {
            switch kind {
            case .songFileNotRead, .songFileNotReadToChange, .refused: subject?.base as? URL
            case .notSaved, .notTidied, .notRead, .notListed, .other: nil
            }
        }

        /// What trying it again does: a refused change reads its file
        /// again, as nothing can be saved over it until it is read.
        var retried: Problem {
            guard case .refused = kind, let songFile else { return self }
            return .songFileNotRead(what, file: songFile)
        }

        /// The sentence, beginning "Still" when it failed `again`, said as
        /// its owner's when someone else is `practicing`.
        func sentence(again: Bool, practicing: Owner?) -> String {
            let couldnt = again ? "Still couldn't" : "Couldn't"
            let what = owner == practicing ? what : whose
            return switch kind {
            case .notSaved, .notTidied: "\(couldnt) save \(what)."
            case .notRead: "\(couldnt) read \(what) from your journal."
            case .songFileNotRead:
                "\(couldnt) read \(what), so what was saved isn't shown; it's still in the "
                    + "song's folder."
            case .songFileNotReadToChange:
                "\(couldnt) read \(what) to save a change to it; what was saved is still in "
                    + "the song's folder."
            case .refused(.isNotMade):
                "Your change to \(what) wasn't saved: what was saved before couldn't be read, "
                    + "and saving would have erased it."
            case .refused(.lastsUntilLeft):
                "Your change to \(what) lasts only until you leave the song: what was saved "
                    + "before couldn't be read, and saving would have erased it."
            case .notListed: "\(couldnt) list \(what)."
            case .other: "\(couldnt) \(what)."
            }
        }

        /// What to do about it.
        var advice: String {
            let canOpen =
                "\(LibraryLocation.connectTheDrive) and that you can open the file in Finder"
            return switch kind {
            case .songFileNotRead, .songFileNotReadToChange: "\(canOpen), then click Try Again."
            case .refused(.isNotMade): "\(canOpen), click Try Again, then make your change again."
            case .refused(.lastsUntilLeft):
                "\(canOpen), then click Try Again to put back what was saved."
            case .notRead, .notListed:
                "\(LibraryLocation.connectTheDrive), then try again."
            case .notSaved:
                "\(Self.freeSpace), then click Try Again. Until then, PracticeKit keeps what "
                    + "wasn't saved while it's open."
            case .notTidied:
                "\(Self.freeSpace), then click Try Again. Otherwise, PracticeKit tries again the "
                    + "next time it opens."
            case .other: "\(Self.freeSpace), then try again."
            }
        }
    }
}

/// A failure said as its owner's.
extension LibraryProblems.Problem {
    /// What to check when work that writes fails: a drive named only as an
    /// if, as most libraries are on the Mac itself.
    static let freeSpace =
        "Check that your Mac has free space and, if your library is on an external drive, "
        + "that it's connected"

    /// What it was, said as its owner's: "your goal" as "Alex's goal",
    /// "start today's quiz" as "start today's quiz for Alex".
    var whose: String {
        guard let owner else { return what }
        let words = what.split(separator: " ", omittingEmptySubsequences: false)
        guard words.contains(where: { $0 == "you" || $0 == "your" }) else {
            return "\(what) for \(owner.name)"
        }
        return words.map { word in
            switch word {
            case "your": "\(owner.name)'s"
            case "you": owner.name
            default: String(word)
            }
        }
        .joined(separator: " ")
    }

    /// It, as `owner`'s.
    func owned(by owner: LibraryProblems.Owner?) -> Self {
        var owned = self
        owned.owner = owner
        return owned
    }
}
