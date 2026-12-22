import Foundation

/// What couldn't be done, and how it is said: the sentence, its advice,
/// and whose it was.
extension LibraryProblems {
    /// Something that couldn't be done, named for the person.
    public struct Problem: Hashable {
        enum Kind: Hashable {
            case notSaved, notRead, songFileNotRead, notListed, other
            /// A deletion done again, unasked, as `Redone` says.
            case notDeleted(Redone)
            /// A save done again, unasked, as `Redone` says.
            case notTidied(Redone)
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
        /// each names (a song's file); or one value of it, so only a later
        /// save of that value does (a session's rating, apart from its
        /// song's, both kept by the session).
        enum Extent: Hashable {
            case whole, part
        }

        /// When work that failed is done again, unasked.
        enum Redone: Hashable {
            /// As the library next opens: a session left open ending.
            case asTheLibraryOpens
            /// As the journal next opens: a removal it left unfinished.
            case asTheJournalOpens
            /// As the song next opens: the key heard in it.
            case asTheSongOpens

            /// When, said after the advice.
            var triedAgain: String {
                switch self {
                case .asTheLibraryOpens, .asTheJournalOpens: Problem.triedAsItOpens
                case .asTheSongOpens:
                    "Otherwise, PracticeKit tries again the next time you open the song."
                }
            }
        }

        /// A part of a song: one of its files, or what the journal keeps
        /// of it.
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
        /// its file, which each save writes whole: "speed" of "Harbor
        /// Road". A later save of the file replaces this one, whatever part
        /// it names.
        public static func notSaved(
            _ part: String, ofSong song: String, subject: some Hashable
        ) -> Problem {
            Problem(
                kind: .notSaved, what: "\(song)'s \(part)", subject: AnyHashable(subject),
                songPart: SongPart(song: song, part: part), extent: .whole)
        }

        /// `what`, put right as the library opens, couldn't be saved: "the
        /// session left open when PracticeKit last quit". The next opening
        /// puts it right again, so quitting loses nothing.
        public static func notTidied(_ what: String) -> Problem {
            Problem(kind: .notTidied(.asTheLibraryOpens), what: what)
        }

        /// `part` of the song named `song`, worked out from it as it opens
        /// (the key heard in it), couldn't be saved in `file`. The song's
        /// next opening works it out again, so quitting loses nothing; a
        /// later save of the file's replaces this one.
        public static func notTidied(_ part: String, ofSong song: String, file: URL) -> Problem {
            Problem(
                kind: .notTidied(.asTheSongOpens), what: "\(song)'s \(part)",
                subject: AnyHashable(file), songPart: SongPart(song: song, part: part))
        }

        /// The whole of `file`, holding `part` of the song named `song`
        /// worked out as it opens (its sections suggested), couldn't be
        /// saved. The song's
        /// next opening works it out again, so leaving loses nothing; a
        /// later save of the file stands in for it, as it writes all the
        /// song shows, and it for none but another like it, so it never
        /// stands in for the person's.
        static func notTidied(whole part: String, ofSong song: String, file: URL) -> Problem {
            var problem = notTidied(part, ofSong: song, file: file)
            problem.extent = .whole
            return problem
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

        /// Whether a later attempt stands in for this one. A read reads
        /// afresh, and a save of a subject sets it anew, so only the latest
        /// counts; any other save carries what was done at its moment (a
        /// rep, an answer), so every one is kept.
        var isReplacedByLater: Bool {
            kind == .notRead || kind == .notListed || subject != nil
        }

        /// Whether this stands in for `earlier`, a failure said before: a
        /// read, a listing or a save of one value like it, or a save of the
        /// whole of the same subject for the same owner, whatever either
        /// names ("speed", then "mix and speed"), as each writes it anew;
        /// so does the person's save of a song's file for what the song
        /// worked out of it as it opened (``notTidied(whole:ofSong:file:)``),
        /// never the other way.
        func standsIn(for earlier: Problem) -> Bool {
            guard isReplacedByLater else { return false }
            guard extent == .whole, earlier.extent == .whole else { return self == earlier }
            let isLike = kind == earlier.kind || earlier.kind == .notTidied(.asTheSongOpens)
            return isLike && subject == earlier.subject && owner == earlier.owner
        }

        /// The song file it couldn't read, or wouldn't save over.
        var songFile: URL? {
            switch kind {
            case .songFileNotRead, .songFileNotReadToChange, .refused: subject?.base as? URL
            case .notSaved, .notTidied, .notRead, .notListed, .notDeleted, .other: nil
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
            case .notRead: "\(couldnt) read \(what) from your practice history."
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
            case .notDeleted: "\(couldnt) delete \(what)."
            case .other: "\(couldnt) \(what)."
            }
        }

        /// What to do about it, true of where its work was: a file beside
        /// a song, the library's folder, or the journal, kept on the Mac.
        /// Each step is a sentence of its own.
        var advice: String {
            // Show in Finder shows beside each, selecting the file.
            let canOpen =
                "Click Show in Finder and check that you can open the file it selects. If your "
                + "library is on an external drive, check that the drive is connected."
            let folder = LibraryLocation.checkTheFolder
            return switch kind {
            case .songFileNotRead, .songFileNotReadToChange: "\(canOpen) Then click Try Again."
            case .refused(.isNotMade):
                "\(canOpen) Then click Try Again, and make your change again."
            case .refused(.lastsUntilLeft):
                "\(canOpen) Then click Try Again to put back what was saved."
            case .notRead:
                "Click Try Again. If that doesn't work, quit PracticeKit and open it again."
            case .notListed: "\(folder) Then click Try Again."
            case .notSaved:
                "\(Self.freeSpace) Then click Try Again. Until then, PracticeKit keeps what "
                    + "wasn't saved while it's open."
            case .notTidied(let redone):
                "\(Self.freeSpace) Then click Try Again. \(redone.triedAgain)"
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
    var isRead: Bool { kind == .notRead || kind == .songFileNotRead }

    /// It, as `owner`'s.
    func owned(by owner: LibraryProblems.Owner?) -> Self {
        var owned = self
        owned.owner = owner
        return owned
    }
}
