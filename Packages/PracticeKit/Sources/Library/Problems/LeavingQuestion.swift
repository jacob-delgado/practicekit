/// What leaving the library now would lose, asked before it does, with
/// what can be done about it: quitting, or choosing another library,
/// whose notice starts afresh. Both ask in two phases (``Phase``): first
/// as things are, then, once leaving has ended what it ends (a session
/// under way, a take being recorded), again should that have lost more.
/// What can be lost: saves that failed, a take still being saved,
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
    public var notSaved: String?
    /// The changes kept only until their song is left, which nothing can
    /// save (``LibraryProblems/keptUntilLeft(by:)``); nil with none.
    public var keptUntilLeft: String?
    /// Whether a take is still being saved, past leaving's wait for it.
    public var isSavingATake: Bool
    /// What each review window would lose of its reply, which this Mac
    /// couldn't keep and Try Again may.
    public var replies: [String]
    /// The songs importing, or waiting their turn behind one that is.
    public var songsImporting: [String]
    /// The songs waiting for the instrument separator, which isn't coming:
    /// its download put off, paused or failed.
    public var songsWaiting: [String]
    /// Whether an export is making mixes.
    public var isExporting: Bool
    /// What leaving would end, in the person's words: "your practice
    /// session", "the take being recorded along with Song A".
    public var goingOn: [String]
    /// Whether everything not named is saved, as leaving knows it to be.
    public var everythingElseIsSaved: Bool

    /// `leaving` losing what is given, `everythingElseIsSaved` or not, and
    /// ending what is `goingOn`, in `phase`.
    public init(
        _ leaving: Leaving, notSaved: String? = nil, keptUntilLeft: String? = nil,
        isSavingATake: Bool = false, replies: [String] = [], songsImporting: [String] = [],
        songsWaiting: [String] = [], isExporting: Bool = false, goingOn: [String] = [],
        everythingElseIsSaved: Bool, phase: Phase = .beforeEnding
    ) {
        self.leaving = leaving
        self.phase = phase
        self.notSaved = notSaved
        self.keptUntilLeft = keptUntilLeft
        self.isSavingATake = isSavingATake
        self.replies = replies
        self.songsImporting = songsImporting
        self.songsWaiting = songsWaiting
        self.isExporting = isExporting
        self.goingOn = goingOn
        self.everythingElseIsSaved = everythingElseIsSaved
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
    /// it has ended what it ends, lose more than the person accepted.
    public var needsAsking: Bool {
        guard !losses.isEmpty || !endsSaid.isEmpty else { return false }
        guard case .afterEnding(let accepted) = phase else { return true }
        return savesLost != accepted.savesLost
            || everythingElseIsSaved != accepted.everythingElseIsSaved
    }

    /// The alert's title: the first loss's, what can be put right first,
    /// then what is being saved, what was written, and the work going on;
    /// with none, the question of ending what is going on.
    public var title: String {
        losses.first?.title ?? (endsSaid.isEmpty ? "" : "Choose another library now?")
    }

    /// The alert's text: what follows the title, then each other loss in
    /// full, then what leaving also ends, and "Everything else is saved."
    /// when it is.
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
            everythingElseIsSaved && leaving.saysEverythingElseIsSaved
            ? ["Everything else is saved."] : []
        return ([first.followingTitle] + losses.dropFirst().map(\.inFull) + also + saved)
            .joined(separator: "\n\n")
    }

    /// The alert's buttons, the first Return's: Try Again where it could
    /// help, Wait for a take being saved, otherwise staying, named for
    /// what it keeps going, as leaving loses what is named. With nothing
    /// lost, Return leaves. Staying isn't offered once leaving has ended
    /// what it ends, nor beside Wait.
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
        // Waiting is what staying would do, and the take is kept.
        if isSavingATake {
            return [Choice(title: "Wait", answer: .tryAgain, isDestructive: false), anyway]
        }
        let stayNamed = Choice(title: first.stay, answer: .stay, isDestructive: false)
        return (hasEnded ? [] : [stayNamed]) + [anyway]
    }

    /// The choice Escape makes: staying, whatever it is called; none once
    /// staying isn't offered.
    public var escapeChoice: Choice? { choices.first { $0.answer == .stay } }

    /// Whether leaving has ended what it ends.
    private var hasEnded: Bool { phase != .beforeEnding }

    /// Whether Try Again could save some of it.
    private var canTryAgain: Bool { notSaved != nil || !repliesLost.isEmpty }

    /// What leaving ends that is said: what is going on, before it ends,
    /// as choosing another library asks; nothing in the window says the
    /// library's change ends them. Quitting ends them as a Mac app does,
    /// saved as if stopped, unasked.
    private var endsSaid: [String] {
        leaving == .choosingAnotherLibrary && !hasEnded ? goingOn : []
    }

    /// The replies lost: quitting closes their review windows; choosing
    /// another library leaves them open, with their replies.
    private var repliesLost: [String] { leaving == .quitting ? replies : [] }

    /// One thing leaving would lose: its title, said when it comes first,
    /// what follows that, the whole of it, said after another's title, and
    /// what staying does about it, when it comes first.
    private struct Loss: Equatable {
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
    private var losses: [Loss] {
        savesLost + (leaving.asksAboutWorkGoingOn ? workLost : [])
    }

    /// What was saved, or was being, that leaving would lose: what can be
    /// put right first, then what is being saved, then what was written.
    private var savesLost: [Loss] {
        let changes = "Some changes couldn't be saved"
        var losses = [notSaved, keptUntilLeft].compactMap(\.self).map {
            Loss(title: changes, said: $0)
        }
        if isSavingATake {
            let title = "A take is still being saved"
            losses.append(
                Loss(
                    title: title, followingTitle: leaving.takeLost,
                    inFull: "\(title). \(leaving.takeLost)"))
        }
        if !repliesLost.isEmpty {
            let title =
                repliesLost.count == 1
                ? "Your reply isn't kept on this Mac" : "Your replies aren't kept on this Mac"
            losses.append(Loss(title: title, said: repliesLost.joined(separator: "\n\n")))
        }
        return losses
    }

    /// The work going on that leaving would stop: songs importing, songs
    /// waiting to, and an export.
    private var workLost: [Loss] {
        var losses: [Loss] = []
        if !songsImporting.isEmpty { losses.append(importing(songsImporting)) }
        if !songsWaiting.isEmpty { losses.append(waiting(songsWaiting)) }
        if isExporting {
            let lost =
                "\(leaving.ifNow), the export stops. The mixes made so far are kept, and "
                + "exporting again goes on from them."
            let title = "Practice mixes are still being made"
            losses.append(
                Loss(
                    title: title, followingTitle: lost, inFull: "\(title). \(lost)",
                    stay: "Keep Exporting"))
        }
        return losses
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

    /// What becomes of a take still being saved: the app quitting loses
    /// it; choosing another library saves it on, but says a failure only
    /// in the library left.
    fileprivate var takeLost: String {
        switch self {
        case .quitting: "\(ifNow), it's lost."
        case .choosingAnotherLibrary: "\(ifNow) and it can't be saved, you won't be told."
        }
    }

    /// Whether the songs importing and an export are asked about.
    fileprivate var asksAboutWorkGoingOn: Bool { self == .quitting }

    /// Whether "Everything else is saved." is said after what is lost.
    fileprivate var saysEverythingElseIsSaved: Bool { self == .quitting }
}
