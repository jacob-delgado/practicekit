import Foundation

/// What couldn't be done, and how it is said: the sentence, its advice,
/// and whose it was.
extension LibraryProblems {
    /// Something that couldn't be done, named for the person.
    public struct Problem: Hashable {
        enum Kind: Hashable {
            case notSaved, notRead, notListed, other
            /// A deletion done again, unasked, as `Redone` says.
            case notDeleted(Redone)
            /// A save done again, unasked, as `Redone` says.
            case notTidied(Redone)
        }

        let kind: Kind
        let what: String
        /// What a save sets, when a later save of it replaces this one.
        var subject: AnyHashable?
        /// Whose work it was, nil for the library's, which is everyone's:
        /// another person's work of the same never replaces it.
        var owner: Owner?
        /// The song it is part of, when it is: said once for all of a
        /// song's parts that failed ("Harbor Road's key name and speed").
        var songPart: SongPart?
        /// How much of `subject` it sets.
        var extent = Extent.part
        /// What several failing alike are named after their count, when
        /// each is one of many alike: "of your takes recorded along with
        /// Harbor Road".
        var several: String?
        /// Whether it is the people not read: while nobody practices, so
        /// nothing is recorded or saved for anyone, it stays said, as its
        /// Try Again is the way to read them.
        var isPeopleNotRead = false
        /// A name its words end with, a song's title, said as it is, never
        /// as anyone's: "love you to".
        var name: String?

        /// How much of its subject a save sets: all of it, from what is
        /// shown, so a later save stands in for an earlier one whatever
        /// each names (a person's setup of a song); one value of it, so
        /// only a later save of that value does (a session's rating, apart
        /// from its song's, both kept by the session); or the changes
        /// one holder made over it unread, so only that holder's later
        /// save does (a window's change to a setup it couldn't read).
        enum Extent: Hashable {
            case whole, part
            case changes(heldBy: AnyHashable)
        }

        /// When work that failed is done again, unasked.
        enum Redone: Hashable {
            /// As the library next opens: a session left open ending.
            case asTheLibraryOpens
            /// As the journal next opens: a removal it left unfinished.
            case asTheJournalOpens

            /// When, said after the advice.
            var triedAgain: String { Problem.triedAsItOpens }
        }

        /// A part of a song the journal keeps: the person's setup of it.
        struct SongPart: Hashable {
            let song: String
            let part: String
        }

        /// `what` couldn't be saved: "your goal", "the card's review".
        public static func notSaved(_ what: String) -> Problem {
            Problem(kind: .notSaved, what: what)
        }

        /// `one`, one of many alike, couldn't be saved: "your take recorded
        /// along with Harbor Road". Several failing are named by their
        /// count before `several`, "2 of your takes recorded along with
        /// Harbor Road", so a second never reads as the first. Each is
        /// kept, as ``notSaved(_:)`` is. `name`, a song's title both end
        /// with, is said as it is, though it says "you" or is part of
        /// "your".
        public static func notSaved(_ one: String, several: String, naming name: String) -> Problem
        {
            var problem = notSaved(one)
            problem.several = several
            problem.name = name
            return problem
        }

        /// `what`, a value of `subject`, couldn't be saved: "the change to
        /// your goal" of that goal. A later save of the same value, named
        /// alike, replaces this one, so trying again never undoes a newer
        /// change; one of another of the subject's values never does.
        public static func notSaved(_ what: String, of subject: some Hashable) -> Problem {
            Problem(kind: .notSaved, what: what, subject: AnyHashable(subject))
        }

        /// `part` of the song named `song` couldn't be saved in `subject`,
        /// which each save writes whole: "speed" of "Harbor Road", in the
        /// person's setup of it. A later save of the subject replaces this
        /// one, whatever part it names.
        public static func notSaved(
            _ part: String, ofSong song: String, subject: some Hashable
        ) -> Problem {
            Problem(
                kind: .notSaved, what: "\(song)'s \(part)", subject: AnyHashable(subject),
                songPart: SongPart(song: song, part: part), extent: .whole)
        }

        /// `part` of the song named `song` couldn't be saved in `subject`
        /// over what couldn't be read: "speed" of "Harbor Road", changed in
        /// `holder`, a window whose read of the person's setup of it
        /// failed. Its save writes only the changes `holder` made since
        /// what it played, over what it reads first, so it stands in only
        /// for `holder`'s earlier one, which it holds too, and no other
        /// save of `subject` stands in for it: each writes its own changes.
        /// Try Again, Quit and ``LibraryProblems/saveHeld(before:)``, as a
        /// window reads `subject` again, save it.
        public static func notSaved(
            _ part: String, ofSong song: String, subject: some Hashable,
            heldBy holder: some Hashable
        ) -> Problem {
            var problem = notSaved(part, ofSong: song, subject: subject)
            problem.extent = .changes(heldBy: AnyHashable(holder))
            return problem
        }

        /// `what`, put right as the library opens, couldn't be saved: "the
        /// session left open when PracticeKit last quit". The next opening
        /// puts it right again, so quitting loses nothing.
        public static func notTidied(_ what: String) -> Problem {
            Problem(kind: .notTidied(.asTheLibraryOpens), what: what)
        }

        /// `what` couldn't be deleted: "the recorded takes of people who
        /// were removed". The library deletes it again as it next opens, so
        /// quitting loses nothing.
        public static func notDeleted(_ what: String) -> Problem {
            Problem(kind: .notDeleted(.asTheLibraryOpens), what: what)
        }

        /// `what`, kept in the journal, couldn't be deleted: "the practice
        /// of people who were removed". The journal deletes it again as it
        /// next opens, so quitting loses nothing.
        public static func notDeleted(fromJournal what: String) -> Problem {
            Problem(kind: .notDeleted(.asTheJournalOpens), what: what)
        }

        /// `what`, of `subject`, couldn't be deleted: "Sam's recorded
        /// takes", of the person removed by their ID, so two of one name
        /// are two problems. The library deletes it again as it next
        /// opens; a later attempt of the same replaces this one.
        public static func notDeleted(_ what: String, of subject: some Hashable) -> Problem {
            Problem(
                kind: .notDeleted(.asTheLibraryOpens), what: what, subject: AnyHashable(subject))
        }

        /// `what` couldn't be read: "today's goals", "this week".
        public static func notRead(_ what: String) -> Problem {
            Problem(kind: .notRead, what: what)
        }

        /// The people who practice here couldn't be read: while nobody
        /// practices, it can't be put away (``LibraryProblems/canDismiss``).
        public static var peopleNotRead: Problem {
            var problem = notRead("the people who practice here")
            problem.isPeopleNotRead = true
            return problem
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

        /// Whether a later attempt stands in for this one. A read reads
        /// afresh, and a save of a subject sets it anew, so only the latest
        /// counts; any other save carries what was done at its moment (a
        /// rep, an answer), so every one is kept.
        var isReplacedByLater: Bool {
            kind == .notRead || kind == .notListed || subject != nil
        }

        /// Whether this stands in for `earlier`, a failure said before: a
        /// read, a listing or a save of one value like it, or a save of the
        /// whole of the same subject for the same owner, or of the same
        /// holder's changes to it, whatever either names ("speed", then
        /// "mix and speed"), as each writes it anew.
        func standsIn(for earlier: Problem) -> Bool {
            guard isReplacedByLater else { return false }
            guard extent != .part, extent == earlier.extent else { return self == earlier }
            return isOfTheSameSubject(as: earlier)
        }

        /// Whether `other` is a save of the same subject for the same
        /// owner as this.
        func isOfTheSameSubject(as other: Problem) -> Bool {
            kind == other.kind && subject == other.subject && owner == other.owner
        }

        /// Whether this saves changes held over `save`'s subject unread,
        /// by any holder, for the same owner.
        func isChangeHeld(over save: Problem) -> Bool {
            guard case .changes = extent else { return false }
            return isOfTheSameSubject(as: save)
        }

        /// The sentence, beginning "Still" when it failed `again`, said as
        /// its owner's when someone else is `practicing`.
        func sentence(again: Bool, practicing: Owner?) -> String {
            let couldnt = again ? "Still couldn't" : "Couldn't"
            let what = owner == practicing ? what : whose
            return switch kind {
            case .notSaved, .notTidied: "\(couldnt) save \(what)."
            case .notRead: "\(couldnt) read \(what) from your practice history."
            case .notListed: "\(couldnt) list \(what)."
            case .notDeleted: "\(couldnt) delete \(what)."
            case .other: "\(couldnt) \(what)."
            }
        }

        /// What to do about it, true of where its work was: the library's
        /// folder, or the journal, kept on the Mac; for work that writes,
        /// as `cause`, why it failed, asks. Each step is a sentence of its
        /// own.
        func advice(after cause: FileWriteFailure) -> String {
            let folder = LibraryLocation.checkTheFolder
            return switch kind {
            case .notRead:
                "Click Try Again. If that doesn't work, quit PracticeKit and open it again."
            case .notListed: "\(folder) Then click Try Again."
            case .notSaved: "\(Self.whatToDo(after: cause)) \(Self.keptMeanwhile)"
            case .notTidied(let redone): "\(Self.whatToDo(after: cause)) \(redone.triedAgain)"
            case .notDeleted(.asTheJournalOpens):
                "Click Try Again. \(Redone.asTheJournalOpens.triedAgain)"
            case .notDeleted(let redone): "\(folder) Then click Try Again. \(redone.triedAgain)"
            case .other: "\(Self.freeSpace) Then try again."
            }
        }
    }
}

/// A failure said as its owner's.
extension LibraryProblems.Problem {
    /// What to check when work that writes fails, in whole sentences: a
    /// drive named only as an if, as most libraries are on the Mac itself.
    /// A caller adds what to click.
    static let freeSpace =
        "Check that your Mac has free space. If your library is on an external drive, check "
        + "that the drive is connected."

    /// What to do when work that writes failed for `cause`, then Try
    /// Again, in whole sentences: every check when why is unknown.
    static func whatToDo(after cause: FileWriteFailure) -> String {
        switch cause {
        case .diskFull: "Your Mac is out of space. Free up some space, then click Try Again."
        case .notAllowed:
            "PracticeKit isn't allowed to change the folder it saves in: it's locked, you "
                + "can't write to it, or its drive is read-only. Check it with File › Get Info "
                + "in Finder, then click Try Again."
        case .other: "\(freeSpace) Then click Try Again."
        }
    }

    /// What happens to a save that failed until it's tried again.
    static let keptMeanwhile = "Until then, PracticeKit keeps what wasn't saved while it's open."

    /// What the library does with work it goes on with as it next opens.
    static let triedAsItOpens = "Otherwise, PracticeKit tries again the next time it opens."

    /// What it was, said as its owner's: "your goal" as "Alex's goal",
    /// "start today's quiz" as "start today's quiz for Alex".
    var whose: String { Self.said(what, as: owner, keeping: name) }

    /// `what` said as `owner`'s, as ``whose`` says it: each "your" and
    /// "you" in it as theirs, or, with neither, "for" them after it. `name`,
    /// when `what` ends with it, is said as it is.
    private static func said(
        _ what: String, as owner: LibraryProblems.Owner?, keeping name: String?
    ) -> String {
        guard let owner else { return what }
        let kept = name.flatMap { what.hasSuffix($0) ? $0 : nil } ?? ""
        guard let theirs = theirs(String(what.dropLast(kept.count)), as: owner) else {
            return "\(what) for \(owner.name)"
        }
        return theirs + kept
    }

    /// `words` with each "your" and "you" in them as `owner`'s; nil with
    /// neither.
    private static func theirs(_ words: String, as owner: LibraryProblems.Owner) -> String? {
        let split = words.split(separator: " ", omittingEmptySubsequences: false)
        guard split.contains(where: { $0 == "you" || $0 == "your" }) else { return nil }
        return split.map { word in
            switch word {
            case "your": "\(owner.name)'s"
            case "you": owner.name
            default: String(word)
            }
        }
        .joined(separator: " ")
    }

    /// Failed saves, `problems`, named in a list, as the person
    /// `practicing` reads it: each once, and each song once with what of
    /// it wasn't saved, "Harbor Road's key name, speed and key setting";
    /// several of many alike by their count, "2 of your takes recorded
    /// along with Harbor Road".
    static func names(of problems: [Self], practicing: LibraryProblems.Owner?) -> [String] {
        // Said as theirs only when someone else's, so a song's parts the
        // library's and the person's are said together.
        let saidOwner = { (problem: Self) in problem.owner == practicing ? nil : problem.owner }
        var named: [Named] = []
        for problem in problems {
            let isNamed = { (other: Self) in
                saidOwner(other) == saidOwner(problem)
                    && (problem.songPart.map { $0.song == other.songPart?.song }
                        ?? (other.what == problem.what))
            }
            guard let index = named.firstIndex(where: { isNamed($0.first) }) else {
                named.append(Named(first: problem, parts: problem.songPart.map { [$0.part] } ?? []))
                continue
            }
            named[index].count += 1
            if let part = problem.songPart?.part, !named[index].parts.contains(part) {
                named[index].parts.append(part)
            }
        }
        return named.map { name in
            let what =
                name.first.songPart.map { "\($0.song)'s \(listed(name.parts))" }
                ?? name.first.named(count: name.count)
            return said(what, as: saidOwner(name.first), keeping: name.first.name)
        }
    }

    /// One name in a list of failed saves: the first it names, the parts
    /// of its song it names, and how many it names.
    private struct Named {
        let first: LibraryProblems.Problem
        var parts: [String]
        var count = 1
    }

    /// What `count` failing alike are named: by their count when each is
    /// one of many alike, as ``several`` names them; otherwise as one.
    private func named(count: Int) -> String {
        guard count > 1, let several else { return what }
        return "\(count) \(several)"
    }

    /// A song's parts in a list: "chords and lyrics"; "key name, speed
    /// and key setting", where a part with an "and" of its own goes last
    /// and ends the list.
    static func listed(_ parts: [String]) -> String {
        let withAnAnd = parts.filter { $0.contains(" and ") }
        guard withAnAnd.count == 1 else { return parts.formatted(.list(type: .and)) }
        return (parts.filter { !$0.contains(" and ") } + withAnAnd).joined(separator: ", ")
    }

    /// Whether it is a read, which a switch of who's practicing ends for
    /// someone else, as what it read into goes with it.
    var isRead: Bool { kind == .notRead }

    /// It, as `owner`'s.
    func owned(by owner: LibraryProblems.Owner?) -> Self {
        var owned = self
        owned.owner = owner
        return owned
    }
}
