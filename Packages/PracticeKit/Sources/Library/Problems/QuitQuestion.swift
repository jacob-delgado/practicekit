/// What quitting now would lose, asked before it does, with what can be
/// done about it: saves that failed, a take still being saved, replies a
/// review window would lose, songs still importing or waiting to, and an
/// export making mixes.
public struct QuitQuestion: Equatable, Sendable {
    /// The saves that failed, said as the window's notice says them
    /// (``LibraryProblems/lost(by:)``); nil with none.
    public var notSaved: String?
    /// The changes kept only until their song is left, which nothing can
    /// save (``LibraryProblems/keptUntilLeft(by:)``); nil with none.
    public var keptUntilLeft: String?
    /// Whether a take is still being saved, past Quit's wait for it.
    public var isSavingATake: Bool
    /// What each review window would lose of its reply.
    public var replies: [String]
    /// Whether a reply sent couldn't be kept, which Try Again may keep.
    public var repliesNotKept: Bool
    /// The songs importing, or waiting their turn behind one that is.
    public var songsImporting: [String]
    /// The songs waiting for the instrument separator, which isn't coming:
    /// its download put off, paused or failed.
    public var songsWaiting: [String]
    /// Whether an export is making mixes.
    public var isExporting: Bool
    /// Whether everything not named is saved, as Quit knows it to be.
    public var everythingElseIsSaved: Bool
    /// Whether quitting has ended the take being recorded, the playing and
    /// the session: staying wouldn't put them back, so it isn't offered.
    public var hasEndedWhatQuittingEnds: Bool

    /// Quitting losing what is given, `everythingElseIsSaved` or not.
    public init(
        notSaved: String? = nil, keptUntilLeft: String? = nil, isSavingATake: Bool = false,
        replies: [String] = [], repliesNotKept: Bool = false, songsImporting: [String] = [],
        songsWaiting: [String] = [], isExporting: Bool = false, everythingElseIsSaved: Bool,
        hasEndedWhatQuittingEnds: Bool = false
    ) {
        self.notSaved = notSaved
        self.keptUntilLeft = keptUntilLeft
        self.isSavingATake = isSavingATake
        self.replies = replies
        self.repliesNotKept = repliesNotKept
        self.songsImporting = songsImporting
        self.songsWaiting = songsWaiting
        self.isExporting = isExporting
        self.everythingElseIsSaved = everythingElseIsSaved
        self.hasEndedWhatQuittingEnds = hasEndedWhatQuittingEnds
    }

    /// The person's answer.
    public enum Answer: Equatable, Sendable {
        /// Try what failed again, or wait for what is being saved, then
        /// ask again if any of it would still be lost.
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

    /// The alert's title: the first loss's, what can be put right first,
    /// then what is being saved, what was written, and the work going on.
    public var title: String { losses.first?.title ?? "" }

    /// The alert's text: what follows the title, then each other loss in
    /// full, and "Everything else is saved." when it is.
    public var text: String {
        guard let first = losses.first else { return "" }
        let said = [first.followingTitle] + losses.dropFirst().map(\.inFull)
        return (said + (everythingElseIsSaved ? ["Everything else is saved."] : []))
            .joined(separator: "\n\n")
    }

    /// The alert's buttons, the first Return's: Try Again where it could
    /// help, Wait for a take being saved, otherwise staying, as quitting
    /// loses what is named. Staying isn't offered once quitting has ended
    /// what it ends, nor beside Wait.
    public var choices: [Choice] {
        let quitAnyway = Choice(title: "Quit Anyway", answer: .quitAnyway)
        let cancel = hasEndedWhatQuittingEnds ? [] : [Choice(title: "Cancel", answer: .stay)]
        if canTryAgain {
            return [Choice(title: "Try Again", answer: .tryAgain), quitAnyway] + cancel
        }
        // Waiting is what staying would do, and the take is kept.
        if isSavingATake { return [Choice(title: "Wait", answer: .tryAgain), quitAnyway] }
        let stay = Choice(title: losses.first?.stay ?? "Cancel", answer: .stay)
        return hasEndedWhatQuittingEnds ? [quitAnyway] : [stay, quitAnyway]
    }

    /// The choice Escape makes: staying, whatever it is called; none once
    /// staying isn't offered.
    public var escapeChoice: Choice? { choices.first { $0.answer == .stay } }

    /// One thing quitting would lose: its title, said when it comes first,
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

    /// Each thing quitting would lose, in the order it is asked about.
    private var losses: [Loss] {
        let changes = "Some changes couldn't be saved"
        var losses = [notSaved, keptUntilLeft].compactMap(\.self).map {
            Loss(title: changes, said: $0)
        }
        if isSavingATake {
            let lost = "If you quit now, it's lost."
            losses.append(
                Loss(
                    title: "A take is still being saved", followingTitle: lost,
                    inFull: "A take is still being saved. \(lost)"))
        }
        if !replies.isEmpty {
            let title = replies.count == 1 ? "Your reply isn't sent" : "Your replies aren't sent"
            losses.append(Loss(title: title, said: replies.joined(separator: "\n\n")))
        }
        if !songsImporting.isEmpty { losses.append(Self.importing(songsImporting)) }
        if !songsWaiting.isEmpty { losses.append(Self.waiting(songsWaiting)) }
        if isExporting {
            let lost =
                "If you quit now, the export stops. The mixes made so far are kept, and exporting "
                + "again goes on from them."
            let title = "Practice mixes are still being made"
            losses.append(
                Loss(
                    title: title, followingTitle: lost, inFull: "\(title). \(lost)",
                    stay: "Keep Exporting"))
        }
        return losses
    }

    private static func importing(_ songs: [String]) -> Loss {
        let one = songs.count == 1
        let (stop, they, them) = one ? ("stops", "it", "it") : ("stop", "they", "them")
        let again = "and you'll need to import \(them) again."
        return Loss(
            title: one ? "1 song is still importing" : "\(songs.count) songs are still importing",
            followingTitle: "If you quit now, \(named(songs)) \(stop), \(again)",
            inFull:
                "\(named(songs)) \(one ? "is" : "are") still importing. If you quit now, \(they) "
                + "\(stop), \(again)",
            stay: "Keep Importing")
    }

    private static func waiting(_ songs: [String]) -> Loss {
        let one = songs.count == 1
        let title =
            one ? "1 song is waiting to import" : "\(songs.count) songs are waiting to import"
        let said =
            "\(named(songs)) \(one ? "is" : "are") waiting for the instrument separator. If you "
            + "quit now, you'll need to import \(one ? "it" : "them") again."
        return Loss(title: title, said: said)
    }

    /// Up to three songs by name, then how many more: "A, B, C, and 2 more".
    private static func named(_ songs: [String]) -> String {
        guard songs.count > 3 else { return songs.formatted(.list(type: .and)) }
        return (songs.prefix(3) + ["\(songs.count - 3) more"]).formatted(.list(type: .and))
    }
}
