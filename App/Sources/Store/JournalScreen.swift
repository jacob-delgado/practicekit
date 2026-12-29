import Journal
import Library
import SwiftUI

/// What every window, Settings and a Review window show while the
/// journal isn't open: why, in a sentence, with the buttons that do what
/// it says. Nothing of a journal shows until it opens, so nothing reads or
/// writes a closed one.
struct JournalScreen: View {
    /// Why the journal isn't open; nil when there is nowhere to keep one.
    let problem: JournalProblem?
    /// Whether Try Again, or Start Over, failed.
    var triedAgain = false
    /// How many times Try Again or Start Over was clicked: each that
    /// fails is said.
    var tries = 0
    /// What the write that closed the journal left to say, if anything.
    var afterClose: String?
    let actions: Actions
    /// Whether Start Over is asking first.
    @State private var asksToStartOver = false

    /// What the screen's buttons do.
    struct Actions {
        let tryAgain: () -> Void
        let showInFinder: () -> Void
        /// Nil when this build can't update itself.
        let checkForUpdates: (() -> Void)?
        /// Nil until Start Over is offered.
        let startNewJournal: (() -> Void)?

        /// Buttons that do nothing, for a preview, before Start Over is
        /// offered.
        static var preview: Actions {
            Actions(tryAgain: {}, showInFinder: {}, checkForUpdates: {}, startNewJournal: nil)
        }
    }

    /// The symbol of practice history, not the Journal page's.
    private static let symbol = "clock.arrow.circlepath"

    /// What the screen said last, and at which try, so that a window
    /// showing it after another says nothing more.
    @MainActor private static var said: Said?

    private struct Said: Equatable {
        let words: String
        let tries: Int
    }

    var body: some View {
        Group {
            if let problem {
                EmptyStateView(
                    title: problem.title, symbol: Self.symbol,
                    message: [afterClose, sentence(for: problem)].compactMap(\.self)
                        .joined(separator: " "),
                    actions: buttons(for: problem)
                )
                .alert(Self.startOverQuestion, isPresented: $asksToStartOver) {
                    // The default, as the HIG's Empty Trash: the person
                    // chose Start Over… to get here, and nothing is
                    // deleted. Cancel takes Escape.
                    Button("Start Over", role: .destructive) { actions.startNewJournal?() }
                        .keyboardShortcut(.defaultAction)
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text(Self.startOverSentence)
                }
            } else {
                EmptyStateView(
                    title: Self.noPlaceTitle, symbol: Self.symbol, message: Self.noPlaceSentence)
            }
        }
        // Said as it shows, and at each Try Again that fails: the window
        // turned into it, often mid-practice, with nothing focused.
        .onChange(of: Said(words: words, tries: tries), initial: true) { _, said in
            guard said != Self.said else { return }
            Self.said = said
            AccessibilityNotification.Announcement(said.words).post()
        }
        .onDisappear { Self.said = nil }
    }

    private static let noPlaceTitle = "No Place for Your Practice History"
    private static let noPlaceSentence =
        "This copy of PracticeKit is damaged, so it has nowhere to keep your practice history. "
        + "Download PracticeKit again and replace this copy."

    /// The title and the sentence, as VoiceOver says them.
    private var words: String {
        guard let problem else { return "\(Self.noPlaceTitle). \(Self.noPlaceSentence)" }
        return "\(problem.title). \(sentence(for: problem))"
    }

    /// What Start Over… asks.
    static let startOverQuestion = "Start over with a new practice history?"

    /// What Start Over does, then what it keeps: true of what the
    /// journal holds.
    static let startOverSentence =
        "Everyone starts again: the people who practice here and all their practice. Nothing "
        + "is deleted: your practice history so far is kept on this Mac, but PracticeKit can't "
        + "show it again. Your songs stay in your library."

    /// Why, and what to do about it, naming only buttons the screen has;
    /// once Try Again failed, saying so, and what Start Over keeps.
    private func sentence(for problem: JournalProblem) -> String {
        let sentence = problem.sentence(canCheckForUpdates: actions.checkForUpdates != nil)
        guard triedAgain else { return sentence }
        let startOver =
            actions.startNewJournal == nil
            ? ""
            : " If it still won't open, click Start Over: your practice history so far is kept "
                + "on this Mac."
        return "Trying again didn't work. \(sentence)\(startOver)"
    }

    /// The likeliest buttons, then Start Over, once it is offered.
    private func buttons(for problem: JournalProblem) -> [EmptyStateView.Action] {
        var buttons = likeliestButtons(for: problem)
        if actions.startNewJournal != nil {
            buttons.append(.init(title: "Start Over…") { asksToStartOver = true })
        }
        return buttons
    }

    /// Try Again, the likeliest, and Show in Finder where there is
    /// something to do in Finder; for a journal a newer PracticeKit used,
    /// Check for Updates alone, as Try Again can't open it.
    private func likeliestButtons(for problem: JournalProblem) -> [EmptyStateView.Action] {
        let tryAgain = EmptyStateView.Action(
            title: "Try Again", shortcut: .defaultAction, perform: actions.tryAgain)
        let showInFinder = EmptyStateView.Action(
            title: "Show in Finder", perform: actions.showInFinder)
        switch problem {
        case .openElsewhere:
            return [tryAgain]
        case .notOpened(.newer):
            guard let checkForUpdates = actions.checkForUpdates else { return [] }
            return [
                .init(
                    title: "Check for Updates…", shortcut: .defaultAction,
                    perform: checkForUpdates)
            ]
        // Space is freed in System Settings, never in the folder that
        // keeps the practice history; and where nothing stands in its way,
        // there is nothing to do in Finder.
        case .notOpened(.unavailable(.full)), .saveFailed(.full), .notOpened(.couldNotOpen),
            .saveFailed(nil):
            return [tryAgain]
        case .notOpened, .saveFailed:
            return [tryAgain, showInFinder]
        }
    }
}

extension JournalProblem {
    /// What went wrong, as the screen's title: "practice history", never
    /// "journal", which is the Journal page's word.
    fileprivate var title: String {
        switch self {
        case .openElsewhere: "PracticeKit Is Already Open"
        case .notOpened: "Can't Open Your Practice History"
        case .saveFailed: "Your Last Change Wasn't Saved"
        }
    }

    /// Why, and what to do about it; a newer journal's says Check for
    /// Updates only where it is offered.
    fileprivate func sentence(canCheckForUpdates: Bool) -> String {
        switch self {
        case .openElsewhere:
            "Another copy of PracticeKit has your practice history open. Quit it, then click "
                + "Try Again."
        case .notOpened(.newer):
            "Your practice history was last used by a newer version of PracticeKit, which this "
                + "one can't read. "
                + (canCheckForUpdates
                    ? "Click Check for Updates to get it."
                    : "Install the newest PracticeKit to open it.")
        case .notOpened(.incomplete):
            "Part of your practice history is missing. If you moved or deleted any of its "
                + "files, put them back (Show in Finder opens its folder), then click Try Again."
        case .notOpened(.unavailable(let unavailability)):
            unavailability.sentence
        case .notOpened(.couldNotOpen):
            "Your practice history is still on this Mac, but PracticeKit couldn't open it. "
                + "Click Try Again."
        case .saveFailed(let unavailability?):
            "Everything before it is safe. \(unavailability.sentence)"
        case .saveFailed(nil):
            "Everything before it is safe. Click Try Again to carry on."
        }
    }
}

extension Journal.Unavailability {
    /// What stands in the way, and how to move it.
    fileprivate var sentence: String {
        switch self {
        case .full:
            "Your Mac is almost out of space: free some in System Settings › General › "
                + "Storage, then click Try Again."
        case .noPermission:
            "PracticeKit isn't allowed to change the folder your practice history is kept in. "
                + "\(LibraryProblems.readAndWriteSteps) Then click Try Again."
        case .inTheWay(let item):
            "Something named “\(item.lastPathComponent)” is in the way of your practice "
                + "history. Click Show in Finder, drag it to your Desktop, then click Try Again."
        }
    }
}

// Framed as the window at its smallest.
#Preview("Couldn't save") {
    JournalScreen(problem: .saveFailed(nil), actions: .preview)
        .frame(width: 760, height: 560)
}

#Preview("Couldn't save, dark") {
    JournalScreen(problem: .saveFailed(nil), actions: .preview)
        .frame(width: 760, height: 560)
        .preferredColorScheme(.dark)
}

#Preview("Out of space") {
    JournalScreen(problem: .saveFailed(.full), actions: .preview)
        .frame(width: 760, height: 560)
}

#Preview("A save that failed as a song moved to the Trash") {
    JournalScreen(
        problem: .saveFailed(nil),
        afterClose: "PracticeKit couldn't move “Harbor Road” to the Trash, so it's still in your "
            + "library.", actions: .preview
    )
    .frame(width: 760, height: 560)
}

#Preview("Couldn't open") {
    JournalScreen(problem: .notOpened(.couldNotOpen), actions: .preview)
        .frame(width: 760, height: 560)
}

#Preview("Newer") {
    JournalScreen(problem: .notOpened(.newer), actions: .preview)
        .frame(width: 760, height: 560)
}

#Preview("Newer, no updates") {
    JournalScreen(
        problem: .notOpened(.newer),
        actions: .init(tryAgain: {}, showInFinder: {}, checkForUpdates: nil, startNewJournal: nil)
    )
    .frame(width: 760, height: 560)
}

#Preview("Not allowed") {
    JournalScreen(problem: .notOpened(.unavailable(.noPermission)), actions: .preview)
        .frame(width: 760, height: 560)
}

#Preview("In the way") {
    JournalScreen(
        problem: .notOpened(
            .unavailable(.inTheWay(URL(filePath: "/Journal/journal.store")))),
        actions: .preview
    )
    .frame(width: 760, height: 560)
}

#Preview("Try Again failed") {
    JournalScreen(
        problem: .notOpened(.couldNotOpen), triedAgain: true,
        actions: .init(
            tryAgain: {}, showInFinder: {}, checkForUpdates: {}, startNewJournal: {})
    )
    .frame(width: 760, height: 560)
}

#Preview("Try Again failed, out of space") {
    JournalScreen(problem: .notOpened(.unavailable(.full)), triedAgain: true, actions: .preview)
        .frame(width: 760, height: 560)
}

#Preview("Already open") {
    JournalScreen(problem: .openElsewhere, actions: .preview)
        .frame(width: 760, height: 560)
}

#Preview("No place for it") {
    JournalScreen(problem: nil, actions: .preview)
        .frame(width: 760, height: 560)
}

#if DEBUG
    #Preview("Start over?") {
        AlertWords(
            title: JournalScreen.startOverQuestion, message: JournalScreen.startOverSentence,
            buttons: ["Start Over", "Cancel"], destructive: "Start Over")
    }
#endif
