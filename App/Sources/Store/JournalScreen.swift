import Journal
import SwiftUI

/// What every window, Settings and a Review window show while the
/// journal isn't open: why, in a sentence, with the buttons that do what
/// it says. Nothing of a journal shows until it opens, so nothing reads or
/// writes a closed one.
struct JournalScreen: View {
    /// Why the journal isn't open; nil when there is nowhere to keep one.
    let problem: JournalProblem?
    /// How many times Try Again was clicked: each that fails is said.
    var tries = 0
    let actions: Actions

    /// What the screen's buttons do.
    struct Actions {
        let tryAgain: () -> Void
        let showInFinder: () -> Void
        /// Nil when this build can't update itself.
        let checkForUpdates: (() -> Void)?

        /// Buttons that do nothing, for a preview.
        static var preview: Actions {
            Actions(tryAgain: {}, showInFinder: {}, checkForUpdates: {})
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
                    title: problem.title, symbol: Self.symbol, message: sentence(for: problem),
                    actions: buttons(for: problem))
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

    /// Why, and what to do about it, naming only buttons the screen has.
    private func sentence(for problem: JournalProblem) -> String {
        problem.sentence(canCheckForUpdates: actions.checkForUpdates != nil)
    }

    /// Try Again, the likeliest, and Show in Finder where there is
    /// something to do in Finder; for a journal a newer PracticeKit used,
    /// Check for Updates alone, as Try Again can't open it.
    private func buttons(for problem: JournalProblem) -> [EmptyStateView.Action] {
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
        // keeps the practice history.
        case .notOpened(.unavailable(.full)), .saveFailed(.full):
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
            "PracticeKit couldn't open your practice history. Click Try Again."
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
            "Your Mac is almost out of space. Free some space (System Settings › General › "
                + "Storage shows what's using it), then click Try Again."
        case .noPermission:
            "PracticeKit isn't allowed to change the folder your practice history is kept in. "
                + "Click Show in Finder, choose File › Get Info, give yourself Read & Write "
                + "under Sharing & Permissions, and choose Apply to enclosed items. Then click "
                + "Try Again."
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
        actions: .init(tryAgain: {}, showInFinder: {}, checkForUpdates: nil)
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

#Preview("Already open") {
    JournalScreen(problem: .openElsewhere, actions: .preview)
        .frame(width: 760, height: 560)
}

#Preview("No place for it") {
    JournalScreen(problem: nil, actions: .preview)
        .frame(width: 760, height: 560)
}
