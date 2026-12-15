import Foundation

/// What choosing another library asks before the switch, which starts
/// the other library's notice afresh, as Quit asks before the app goes
/// (``QuitQuestion``): first what the switch ends, a session under way or
/// a take being recorded, beside any save that failed; then, once those
/// have ended and been saved, what would still be lost.
public struct LibrarySwitchQuestion: Equatable, Sendable {
    /// The saves that failed, said as the window's notice says them
    /// (``LibraryProblems/lost(by:)``); nil with none.
    public var notSaved: String?
    /// The changes kept only until their song is left, which nothing can
    /// save (``LibraryProblems/keptUntilLeft(by:)``); nil with none.
    public var keptUntilLeft: String?
    /// What the switch would end, in the person's words: "your practice
    /// session", "the take being recorded along with Song A". None once
    /// it has ended them.
    public var goingOn: [String]
    /// Whether a take the switch ended is still being saved, past the
    /// wait for it.
    public var isSavingATake: Bool
    /// Whether the switch has ended what it ends: staying wouldn't put
    /// it back, so it isn't offered.
    public var hasEnded: Bool

    /// The switch losing what is given, and ending what is `goingOn`.
    public init(
        notSaved: String? = nil, keptUntilLeft: String? = nil, goingOn: [String] = [],
        isSavingATake: Bool = false, hasEnded: Bool = false
    ) {
        self.notSaved = notSaved
        self.keptUntilLeft = keptUntilLeft
        self.goingOn = goingOn
        self.isSavingATake = isSavingATake
        self.hasEnded = hasEnded
    }

    /// The person's answer.
    public enum Answer: Equatable, Sendable {
        /// Try what failed again, or wait for the take being saved, then
        /// ask again if any of it would still be lost.
        case tryAgain
        /// Choose the other library, ending what is going on and losing
        /// what is named.
        case choose
        /// Stay in this library.
        case stay
    }

    /// One of the alert's buttons.
    public struct Choice: Equatable, Sendable {
        /// What the button says.
        public let title: String
        /// What choosing it answers.
        public let answer: Answer
        /// Whether it loses what the question names: Choose Anyway.
        public let isDestructive: Bool
    }

    /// Whether the switch would lose nothing and end nothing.
    public var isEmpty: Bool { losses.isEmpty && goingOn.isEmpty }

    /// The alert's title: the first loss's, or, with none, the question
    /// of ending what is going on.
    public var title: String {
        losses.first?.title ?? (goingOn.isEmpty ? "" : "Choose another library now?")
    }

    /// The alert's text: what follows the title, then each other loss in
    /// full, then what the switch also ends.
    public var text: String {
        guard let first = losses.first else {
            guard !goingOn.isEmpty else { return "" }
            let end = goingOn.count == 1 ? "ends" : "end"
            return "\(Self.capitalized(endedNamed)) \(end) here, \(savedAsIfStopped)."
        }
        let also =
            goingOn.isEmpty
            ? [] : ["Choosing another library also ends \(endedNamed), \(savedAsIfStopped)."]
        return ([first.followingTitle] + losses.dropFirst().map(\.inFull) + also)
            .joined(separator: "\n\n")
    }

    /// The alert's buttons, the first Return's: Try Again where it could
    /// help, Wait for a take being saved, then choosing; staying first
    /// where only what nothing can save would be lost. With nothing lost,
    /// Return chooses the library. Staying isn't offered once the switch
    /// has ended what it ends, nor beside Wait.
    public var choices: [Choice] {
        let stay = hasEnded ? [] : [Choice(title: "Cancel", answer: .stay, isDestructive: false)]
        guard !losses.isEmpty else {
            return [Choice(title: "Choose Library", answer: .choose, isDestructive: false)] + stay
        }
        let chooseAnyway = Choice(title: "Choose Anyway", answer: .choose, isDestructive: true)
        if notSaved != nil {
            let tryAgain = Choice(title: "Try Again", answer: .tryAgain, isDestructive: false)
            return [tryAgain, chooseAnyway] + stay
        }
        // Waiting is what staying would do, and the take is kept.
        if isSavingATake {
            let wait = Choice(title: "Wait", answer: .tryAgain, isDestructive: false)
            return [wait, chooseAnyway]
        }
        return stay + [chooseAnyway]
    }

    /// The choice Escape makes: staying; none once it isn't offered.
    public var escapeChoice: Choice? { choices.first { $0.answer == .stay } }

    /// One thing the switch would lose: its title, said when it comes
    /// first, what follows that, and the whole of it, said after another's
    /// title.
    private struct Loss {
        let title: String
        let followingTitle: String
        let inFull: String
    }

    /// Each thing the switch would lose, in the order it is asked about.
    private var losses: [Loss] {
        let changes = "Some changes couldn't be saved"
        var losses = [notSaved, keptUntilLeft].compactMap(\.self).map {
            Loss(title: changes, followingTitle: $0, inFull: $0)
        }
        if isSavingATake {
            let title = "A take is still being saved"
            let lost = "If you choose another library now and it can't be saved, you won't be told."
            losses.append(Loss(title: title, followingTitle: lost, inFull: "\(title). \(lost)"))
        }
        return losses
    }

    /// What the switch ends, named: "your practice session and the take
    /// being recorded along with Song A".
    private var endedNamed: String {
        goingOn.formatted(.list(type: .and))
    }

    /// "saved as if you stopped it", or "them".
    private var savedAsIfStopped: String {
        "saved as if you stopped \(goingOn.count == 1 ? "it" : "them")"
    }

    /// `phrase` begun with a capital: "Your practice session".
    private static func capitalized(_ phrase: String) -> String {
        phrase.prefix(1).uppercased() + phrase.dropFirst()
    }
}
