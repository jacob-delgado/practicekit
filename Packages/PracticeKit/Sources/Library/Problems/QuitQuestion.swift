/// What quitting now would lose, asked before it does, with what can be
/// done about it: saves that failed, replies a review window would lose,
/// songs still importing and an export making mixes.
public struct QuitQuestion: Equatable, Sendable {
    /// The saves that failed, said as the window's notice says them
    /// (``LibraryProblems/lost(by:)``); nil with none.
    public var notSaved: String?
    /// What each review window would lose of its reply.
    public var replies: [String]
    /// Whether a reply sent couldn't be kept, which Try Again may keep.
    public var repliesNotKept: Bool
    /// How many songs are importing or waiting to.
    public var songsImporting: Int
    /// Whether an export is making mixes.
    public var isExporting: Bool

    /// Quitting losing what is given: nothing, by default.
    public init(
        notSaved: String? = nil, replies: [String] = [], repliesNotKept: Bool = false,
        songsImporting: Int = 0, isExporting: Bool = false
    ) {
        self.notSaved = notSaved
        self.replies = replies
        self.repliesNotKept = repliesNotKept
        self.songsImporting = songsImporting
        self.isExporting = isExporting
    }

    /// The person's answer.
    public enum Answer: Equatable, Sendable {
        /// Try what failed again, then ask again if any still fails.
        case tryAgain
        /// Quit, losing what is named.
        case quitAnyway
        /// Don't quit.
        case stay
    }

    /// One of the alert's buttons.
    public struct Choice: Equatable, Sendable {
        /// What the button says.
        public let title: String
        /// What choosing it answers.
        public let answer: Answer

        /// Whether it loses what the question names: Quit Anyway.
        public var isDestructive: Bool { answer == .quitAnyway }
    }

    /// Whether quitting would lose nothing.
    public var isEmpty: Bool { losses.isEmpty }

    /// Whether Try Again could save some of it.
    private var canTryAgain: Bool { notSaved != nil || repliesNotKept }

    /// The alert's title: what can be put right first, then what was
    /// written, then the work going on.
    public var title: String {
        if canTryAgain { return "Some changes couldn't be saved" }
        if !replies.isEmpty {
            return replies.count == 1 ? "Your reply isn't sent" : "Your replies aren't sent"
        }
        return songsImporting > 0
            ? "Songs are still importing" : "Practice mixes are still being made"
    }

    /// The alert's text: each loss, then "Everything else is saved.", as
    /// Quit names every one.
    public var text: String {
        (losses + ["Everything else is saved."]).joined(separator: "\n\n")
    }

    /// The alert's buttons, the first Return's: Try Again where it could
    /// help, otherwise staying, as quitting loses what is named.
    public var choices: [Choice] {
        let quitAnyway = Choice(title: "Quit Anyway", answer: .quitAnyway)
        if canTryAgain {
            return [
                Choice(title: "Try Again", answer: .tryAgain), quitAnyway,
                Choice(title: "Cancel", answer: .stay),
            ]
        }
        let stay =
            !replies.isEmpty ? "Cancel" : songsImporting > 0 ? "Keep Importing" : "Keep Exporting"
        return [Choice(title: stay, answer: .stay), quitAnyway]
    }

    /// Each thing quitting would lose, in a sentence or two.
    private var losses: [String] {
        var losses = [notSaved].compactMap(\.self) + replies
        switch songsImporting {
        case 0: break
        case 1:
            losses.append(
                "1 song is still importing. If you quit now, it stops, and you'll need to import "
                    + "it again.")
        default:
            losses.append(
                "\(songsImporting) songs are still importing. If you quit now, they stop, and "
                    + "you'll need to import them again.")
        }
        if isExporting {
            losses.append(
                "If you quit now, the export stops. The mixes made so far are kept, and exporting "
                    + "again goes on from them.")
        }
        return losses
    }
}
