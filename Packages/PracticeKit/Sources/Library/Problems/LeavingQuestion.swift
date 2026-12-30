import Foundation
import PracticeVocabulary

/// What leaving the library now would lose, asked before it does, with
/// what can be done about it: quitting, or choosing another library,
/// whose notice starts afresh. Both ask in two phases (``Phase``): first
/// as things are, then, once leaving has ended what it ends (a session
/// under way, a take being recorded), again should that have lost more.
/// What can be lost: saves that failed, a take still being saved, takes
/// whose rows wait for the journal or for their songs in the Trash,
/// replies this Mac couldn't keep, songs still importing or waiting to,
/// and an export making mixes.
public struct LeavingQuestion: Equatable, Sendable {
    /// Quitting, or choosing another library.
    public typealias Leaving = LibraryProblems.Leaving

    /// How the library is left.
    public let leaving: Leaving
    /// Whether leaving has ended what it ends yet.
    public var phase: Phase
    /// The saves that failed, said as the window's notice says them
    /// (``LibraryProblems/lost(by:)``); nil with none.
    public var notSaved: Lost?
    /// The takes still being saved, past leaving's wait for them, each
    /// by its save's ID (``TakeSaves``), which one that then fails keeps
    /// (``LibraryProblems/say(_:as:failedWith:retry:)``).
    public var takesSaving: Set<UUID>
    /// The takes whose rows wait for the journal to open again, by take
    /// ID, each with the title of the song it was recorded along with:
    /// quitting loses their rows.
    public var takesWaiting: [UUID: String]
    /// The takes whose rows wait for their songs to come back from the
    /// Trash while the app runs, by take ID, each with the title of its
    /// song: quitting loses their rows.
    public var takesWaitingForSongs: [UUID: String]
    /// What each review window would lose of its reply, which this Mac
    /// couldn't keep and Try Again may, known by the report it answers.
    public var replies: [Lost]
    /// The songs importing, or waiting their turn behind one that is.
    public var songsImporting: [String]
    /// The songs waiting for the instrument separator, which isn't coming:
    /// its download put off, paused or failed.
    public var songsWaiting: [String]
    /// The export making mixes, if one is, and how: choosing another
    /// library asks about one running. Quit never meets one, as the
    /// export's sheet refuses Quit while it works.
    public var export: Export?
    /// What leaving would end, in the person's words: "your practice
    /// session", "the take being recorded along with Song A".
    public var goingOn: [String]
    /// Whether everything not named is saved, as leaving knows it to be.
    public var everythingElseIsSaved: Bool

    /// `leaving` losing what is given, `everythingElseIsSaved` or not, and
    /// ending what is `goingOn`, in `phase`.
    public init(
        _ leaving: Leaving, notSaved: Lost? = nil,
        takesSaving: Set<UUID> = [], takesWaiting: [UUID: String] = [:],
        takesWaitingForSongs: [UUID: String] = [:], replies: [Lost] = [],
        songsImporting: [String] = [],
        songsWaiting: [String] = [], export: Export? = nil, goingOn: [String] = [],
        everythingElseIsSaved: Bool, phase: Phase = .beforeEnding
    ) {
        self.leaving = leaving
        self.phase = phase
        self.notSaved = notSaved
        self.takesSaving = takesSaving
        self.takesWaiting = takesWaiting
        self.takesWaitingForSongs = takesWaitingForSongs
        self.replies = replies
        self.songsImporting = songsImporting
        self.songsWaiting = songsWaiting
        self.export = export
        self.goingOn = goingOn
        self.everythingElseIsSaved = everythingElseIsSaved
    }

    /// Some of what leaving would lose, as the question says it, and each
    /// thing in it by an identity it keeps however it is said, so a
    /// question asked again knows what the person accepted whatever its
    /// words are now: "Still couldn't…", or fewer once some were saved.
    public struct Lost: Equatable, Sendable {
        /// What the question says of it.
        public let said: String
        /// Each thing lost, one each, never one for all named alike: a
        /// save that failed, as the failure it is through every try
        /// (``LibraryProblems/lost(by:)``), or a reply, as the report it
        /// answers and who writes it.
        public let ids: Set<UUID>

        /// `said`, losing what `ids` are.
        public init(_ said: String, ids: Set<UUID>) {
            self.said = said
            self.ids = ids
        }
    }

    /// An export making mixes, as choosing another library would cut it
    /// short, from what loses least to what loses most.
    public enum Export: Comparable, Sendable {
        /// Stopping once the mix in hand is made, which choosing another
        /// library lets finish as its window goes.
        case stopping
        /// Running: leaving stops it, keeping the mixes made so far.
        case running
    }

    /// Where leaving is: it asks before it ends what it ends, and again
    /// after.
    public enum Phase: Equatable, Sendable {
        /// What it ends is going on: staying keeps it going.
        case beforeEnding
        /// What it ends has ended, saved as if stopped, so staying
        /// wouldn't put it back. The person accepted losing what
        /// `accepted` named, so only a loss beyond it is asked about.
        indirect case afterEnding(accepted: LeavingQuestion)
    }

    /// The person's answer.
    public enum Answer: Equatable, Sendable {
        /// Try what failed again, or wait for what is being saved, then
        /// ask again if any of it would still be lost.
        case tryAgain
        /// Leave, ending what is going on and losing what is named.
        case leave
        /// Don't leave.
        case stay
    }

    /// One of the alert's buttons.
    public struct Choice: Equatable, Sendable {
        /// What the button says.
        public let title: String
        /// What choosing it answers.
        public let answer: Answer
        /// Whether it loses what the question names: Quit Anyway.
        public let isDestructive: Bool
    }

    /// Whether to ask it: leaving would lose or end something, and, once
    /// it has ended what it ends, lose something the person didn't accept,
    /// whatever the words: a save said again "Still", or fewer of them,
    /// was accepted; so is everything else now known to be saved. A drive
    /// that stopped answering may have lost more, so it is asked.
    public var needsAsking: Bool {
        guard !losses.isEmpty || !endsSaid.isEmpty else { return false }
        guard case .afterEnding(let accepted) = phase else { return true }
        return !known.isSubset(of: accepted.known)
            || (accepted.everythingElseIsSaved && !everythingElseIsSaved)
    }

    /// One thing leaving would lose, known whatever it is said as.
    private enum Known: Hashable {
        /// A save that failed, a reply (``Lost/ids``), a take still being
        /// saved, by its save's ID, which it keeps should the save fail,
        /// or a take whose row waits, by its own.
        case lost(UUID)
        /// A song still to import, importing or waiting to.
        case toImport(String)
        case export
    }

    /// Each thing leaving would lose, whatever it is said as.
    private var known: Set<Known> {
        let lost = (notSaved.map { [$0] } ?? []) + repliesLost
        var known = Set(
            (lost.flatMap(\.ids) + takesSaving + takesWaitingLost.keys
                + takesInTheTrashLost.keys).map(Known.lost))
        known.formUnion((songsImporting + songsWaiting).map(Known.toImport))
        if exportCutShort { known.insert(.export) }
        return known
    }

    /// The alert's title: the first loss's, what can be put right first,
    /// then what is being saved, what was written, and the work going on;
    /// with none, the question of ending what is going on.
    public var title: String {
        losses.first?.title ?? (endsSaid.isEmpty ? "" : "Choose another library now?")
    }

    /// The alert's text: what follows the title, then each other loss in
    /// full, then what leaving also ends, and "Everything else is saved."
    /// when it is: never beside a reply this Mac couldn't keep, which
    /// choosing another library leaves in its window, not lost but not
    /// saved either.
    public var text: String {
        guard let first = losses.first else {
            guard !endsSaid.isEmpty else { return "" }
            let end = endsSaid.count == 1 ? "ends" : "end"
            return "\(Self.capitalized(endedNamed)) \(end) here, \(savedAsIfStopped)."
        }
        let also =
            endsSaid.isEmpty
            ? [] : ["Choosing another library also ends \(endedNamed), \(savedAsIfStopped)."]
        let saved =
            everythingElseIsSaved && replies.count == repliesLost.count
            ? ["Everything else is saved."] : []
        return ([first.followingTitle] + losses.dropFirst().map(\.inFull) + also + saved)
            .joined(separator: "\n\n")
    }

    /// The alert's buttons, the first Return's: Try Again where it could
    /// help, Wait for a take being saved, otherwise staying, named for
    /// what it keeps going, as leaving loses what is named. With nothing
    /// lost, Return leaves. Staying isn't offered once leaving has ended
    /// what it ends.
    public var choices: [Choice] {
        let stay = [Choice(title: "Cancel", answer: .stay, isDestructive: false)]
        let staying = hasEnded ? [] : stay
        guard let first = losses.first else {
            return [Choice(title: leaving.go, answer: .leave, isDestructive: false)] + staying
        }
        let anyway = Choice(title: leaving.anyway, answer: .leave, isDestructive: true)
        if canTryAgain {
            return [Choice(title: "Try Again", answer: .tryAgain, isDestructive: false), anyway]
                + staying
        }
        // Cancel beside Wait goes back to the app, the take still saving.
        if !takesSaving.isEmpty {
            return [Choice(title: "Wait", answer: .tryAgain, isDestructive: false), anyway]
                + staying
        }
        let stayNamed = Choice(title: first.stay, answer: .stay, isDestructive: false)
        return (hasEnded ? [] : [stayNamed]) + [anyway]
    }

    /// The choice Escape makes: staying, whatever it is called; none once
    /// staying isn't offered.
    public var escapeChoice: Choice? { choices.first { $0.answer == .stay } }

    /// Whether leaving has ended what it ends.
    private var hasEnded: Bool { phase != .beforeEnding }

    /// Whether Try Again could save some of it: a take waiting, by
    /// opening the practice history.
    private var canTryAgain: Bool {
        notSaved != nil || !repliesLost.isEmpty || !takesWaitingLost.isEmpty
    }

    /// What leaving ends that is said: what is going on, before it ends,
    /// as choosing another library asks; nothing in the window says the
    /// library's change ends them. Quitting ends them as a Mac app does,
    /// saved as if stopped, unasked.
    private var endsSaid: [String] {
        leaving == .choosingAnotherLibrary && !hasEnded ? goingOn : []
    }

    /// The replies lost: quitting closes their review windows; choosing
    /// another library leaves them open, with their replies.
    private var repliesLost: [Lost] { leaving == .quitting ? replies : [] }

    /// The takes whose rows quitting loses. Choosing another library
    /// asks about none, though it loses them too: their rows wait on, and
    /// the journal opened next, which doesn't know their songs, lets them
    /// go, their sounds kept in their songs' folders and said in its
    /// notice, with Show in Finder.
    private var takesWaitingLost: [UUID: String] { leaving == .quitting ? takesWaiting : [:] }

    /// The takes waiting for their songs in the Trash whose rows quitting
    /// loses. Choosing another library asks about none: their rows wait
    /// on while the app runs, and this library chosen again, a song put
    /// back lists them.
    private var takesInTheTrashLost: [UUID: String] {
        leaving == .quitting ? takesWaitingForSongs : [:]
    }

    /// One thing leaving would lose: its title, said when it comes first,
    /// what follows that, the whole of it, said after another's title, and
    /// what staying does about it, when it comes first.
    private struct Loss {
        let title: String
        let followingTitle: String
        let inFull: String
        var stay = "Cancel"

        /// A loss said the same, first or not.
        init(title: String, said: String) {
            self.init(title: title, followingTitle: said, inFull: said)
        }

        init(title: String, followingTitle: String, inFull: String, stay: String = "Cancel") {
            self.title = title
            self.followingTitle = followingTitle
            self.inFull = inFull
            self.stay = stay
        }
    }

    /// Each thing leaving would lose, in the order it is asked about.
    private var losses: [Loss] { savesLost + workLost }

    /// What was saved, or was being, that leaving would lose: what can be
    /// put right first, then what is being saved, then what was written.
    private var savesLost: [Loss] {
        let changes = "Some changes couldn't be saved"
        var losses = notSaved.map { [Loss(title: changes, said: $0.said)] } ?? []
        if !takesSaving.isEmpty {
            let (title, lost) = (takesSavingTitle, leaving.takesLost(takesSaving.count))
            losses.append(Loss(title: title, followingTitle: lost, inFull: "\(title). \(lost)"))
        }
        if !takesWaitingLost.isEmpty { losses.append(takesUnlisted) }
        if !takesInTheTrashLost.isEmpty { losses.append(takesInTheTrash) }
        if !repliesLost.isEmpty {
            let title =
                repliesLost.count == 1
                ? "Your reply isn't kept on this Mac" : "Your replies aren't kept on this Mac"
            losses.append(
                Loss(title: title, said: repliesLost.map(\.said).joined(separator: "\n\n")))
        }
        return losses
    }

    /// The takes still being saved, as the question says them: "A take is
    /// still being saved"; "Another…" once leaving has ended what it ends,
    /// beyond the takes the person accepted losing, so it never reads as
    /// one of those; "2 takes are still being saved".
    private var takesSavingTitle: String {
        guard takesSaving.count == 1 else {
            return "\(takesSaving.count) takes are still being saved"
        }
        guard case .afterEnding(let accepted) = phase, !accepted.takesSaving.isEmpty,
            !takesSaving.isSubset(of: accepted.takesSaving)
        else { return "A take is still being saved" }
        return "Another take is still being saved"
    }

    /// The takes whose rows wait for the journal, which leaving loses for
    /// good, their recordings kept in their songs' folders, unlisted, by
    /// their songs: only the practice history opened again, as Try Again
    /// opens it, lists them.
    private var takesUnlisted: Loss {
        let one = takesWaitingLost.count == 1
        let count = takesWaitingLost.count.spelledOut
        let title =
            one
            ? "A take isn't in your practice history yet"
            : "\(count.prefix(1).uppercased() + count.dropFirst()) takes aren't in your "
                + "practice history yet"
        let along = "recorded along with \(Self.songs(of: takesWaitingLost))"
        let leaves =
            one
            ? "the take \(along) leaves PracticeKit for good: its recording stays in the song's "
                + "folder"
            : "the takes \(along) leave PracticeKit for good: their recordings stay in their "
                + "songs' folders"
        let lost =
            "\(leaving.ifNow), \(leaves), but can't be listed again. Click Try Again to open "
            + "your practice history and list \(one ? "it" : "them")."
        return Loss(title: title, followingTitle: lost, inFull: "\(title). \(lost)")
    }

    /// The work going on that leaving would stop: songs importing, songs
    /// waiting to, and an export. Choosing another library stops them as
    /// quitting does, as it rebuilds every window for the other library.
    private var workLost: [Loss] {
        var losses: [Loss] = []
        if !songsImporting.isEmpty { losses.append(importing(songsImporting)) }
        if !songsWaiting.isEmpty { losses.append(waiting(songsWaiting)) }
        if exportCutShort { losses.append(exportStopped) }
        return losses
    }

    /// An export running, which choosing another library stops; Quit
    /// never meets one (``export``).
    private var exportCutShort: Bool {
        leaving == .choosingAnotherLibrary && export == .running
    }

    /// An export running, which leaving stops.
    private var exportStopped: Loss {
        let lost =
            "\(leaving.ifNow), the export stops. The mixes made so far are kept, and "
            + "exporting again goes on from them."
        let title = "Practice mixes are still being made"
        return Loss(
            title: title, followingTitle: lost, inFull: "\(title). \(lost)", stay: "Keep Exporting")
    }

    private func importing(_ songs: [String]) -> Loss {
        let one = songs.count == 1
        let (stop, they, them) = one ? ("stops", "it", "it") : ("stop", "they", "them")
        let again = "and you'll need to import \(them) again."
        let named = Self.named(songs)
        return Loss(
            title: one ? "1 song is still importing" : "\(songs.count) songs are still importing",
            followingTitle: "\(leaving.ifNow), \(named) \(stop), \(again)",
            inFull:
                "\(named) \(one ? "is" : "are") still importing. "
                + "\(leaving.ifNow), \(they) \(stop), \(again)",
            stay: "Keep Importing")
    }

    private func waiting(_ songs: [String]) -> Loss {
        let one = songs.count == 1
        let title =
            one ? "1 song is waiting to import" : "\(songs.count) songs are waiting to import"
        let said =
            "\(Self.named(songs)) \(one ? "is" : "are") waiting for the instrument separator. "
            + "\(leaving.ifNow), you'll need to import \(one ? "it" : "them") again."
        return Loss(title: title, said: said)
    }

    /// Up to three songs by name, then how many more: "A, B, C, and 2 more".
    private static func named(_ songs: [String]) -> String {
        guard songs.count > 3 else { return songs.formatted(.list(type: .and)) }
        return (songs.prefix(3) + ["\(songs.count - 3) more"]).formatted(.list(type: .and))
    }

    /// What leaving ends, named: "your practice session and the take
    /// being recorded along with Song A".
    private var endedNamed: String {
        endsSaid.formatted(.list(type: .and))
    }

    /// "saved as if you stopped it", or "them".
    private var savedAsIfStopped: String {
        "saved as if you stopped \(endsSaid.count == 1 ? "it" : "them")"
    }

    /// `phrase` begun with a capital: "Your practice session".
    private static func capitalized(_ phrase: String) -> String {
        phrase.prefix(1).uppercased() + phrase.dropFirst()
    }
}

/// The takes waiting for their songs in the Trash, as the question says
/// them.
extension LeavingQuestion {
    /// The takes whose rows wait for their songs to come back from the
    /// Trash, which quitting loses for good, their recordings in their
    /// songs' folders there: only the songs put back first list them, and
    /// staying, the default, leaves time to.
    private var takesInTheTrash: Loss {
        let one = takesInTheTrashLost.count == 1
        let count = takesInTheTrashLost.count.spelledOut
        let title =
            one
            ? "A take waits for its song in the Trash"
            : "\(count.prefix(1).uppercased() + count.dropFirst()) takes wait for their songs "
                + "in the Trash"
        let songs = Self.songs(of: takesInTheTrashLost)
        let leaves =
            one
            ? "the take recorded along with \(songs) won't show in PracticeKit again: its "
                + "recording stays in the song's folder, in the Trash"
            : "the takes recorded along with \(songs) won't show in PracticeKit again: their "
                + "recordings stay in their songs' folders, in the Trash"
        let lost =
            "\(leaving.ifNow), \(leaves). Put \(songs) back from the sidebar's Trash first, and "
            + "\(one ? "it shows with the song's" : "they show with the songs'") takes."
        return Loss(title: title, followingTitle: lost, inFull: "\(title). \(lost)")
    }

    /// The titles of the songs `takes` were recorded along with, each
    /// once, in order, as a list: "Harbor Road and Night Drive".
    private static func songs(of takes: [UUID: String]) -> String {
        var songs: [String] = []
        for song in takes.values.sorted() where !songs.contains(song) {
            songs.append(song)
        }
        return songs.formatted(.list(type: .and))
    }
}

/// How each way of leaving says what it loses.
extension LibraryProblems.Leaving {
    /// The button that leaves, losing what is named.
    fileprivate var anyway: String {
        switch self {
        case .quitting: "Quit Anyway"
        case .choosingAnotherLibrary: "Choose Anyway"
        }
    }

    /// The button that leaves, losing nothing.
    fileprivate var go: String {
        switch self {
        case .quitting: "Quit"
        case .choosingAnotherLibrary: "Choose Library"
        }
    }

    /// What becomes of `count` takes still being saved: the app quitting
    /// loses them; choosing another library saves them on, but says a
    /// failure only in the library left.
    fileprivate func takesLost(_ count: Int) -> String {
        let (they, theyAre) = count == 1 ? ("it", "it's") : ("they", "they're")
        return switch self {
        case .quitting: "\(ifNow), \(theyAre) lost."
        case .choosingAnotherLibrary: "\(ifNow) and \(they) can't be saved, you won't be told."
        }
    }
}
