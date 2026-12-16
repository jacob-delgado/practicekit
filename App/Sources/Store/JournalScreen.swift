import Journal
import SwiftUI

/// What every window, Settings and a Review window show while the
/// journal isn't open: why, in a sentence, with Try Again. Nothing of a
/// journal shows until it opens, so nothing reads or writes a closed one.
struct JournalScreen: View {
    /// Why the journal isn't open; nil when there is nowhere to keep one.
    let problem: JournalProblem?
    /// How many times Try Again was clicked: each that fails is said.
    var tries = 0
    let tryAgain: () -> Void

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
                    title: problem.title, symbol: Self.symbol, message: problem.advice,
                    actions: [
                        .init(title: "Try Again", shortcut: .defaultAction, perform: tryAgain)
                    ])
            } else {
                EmptyStateView(
                    title: Self.noPlaceTitle, symbol: Self.symbol, message: Self.noPlaceAdvice)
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
    private static let noPlaceAdvice =
        "This copy of PracticeKit is damaged, so it has nowhere to keep your practice history. "
        + "Download PracticeKit again and replace this copy."

    /// The title and the sentence, as VoiceOver says them.
    private var words: String {
        guard let problem else { return "\(Self.noPlaceTitle). \(Self.noPlaceAdvice)" }
        return "\(problem.title). \(problem.advice)"
    }
}

extension JournalProblem {
    /// What went wrong, as the screen's title: "practice history", never
    /// "journal", which is the Journal page's word.
    fileprivate var title: String {
        switch self {
        case .openElsewhere: "PracticeKit Is Already Open"
        case .couldNotOpen: "Can't Open Your Practice History"
        case .saveFailed: "Your Last Change Wasn't Saved"
        }
    }

    /// What to do about it, ending with Try Again.
    fileprivate var advice: String {
        switch self {
        case .openElsewhere:
            "Another copy of PracticeKit has your practice history open. Quit it, then click "
                + "Try Again."
        case .couldNotOpen:
            "PracticeKit couldn't open your practice history. Click Try Again."
        case .saveFailed:
            "Everything before it is safe. Check that your Mac has free space, then click "
                + "Try Again to carry on."
        }
    }
}

// Framed as the window at its smallest.
#Preview("Couldn't save") {
    JournalScreen(problem: .saveFailed) {}
        .frame(width: 760, height: 560)
}

#Preview("Couldn't save, dark") {
    JournalScreen(problem: .saveFailed) {}
        .frame(width: 760, height: 560)
        .preferredColorScheme(.dark)
}

#Preview("Couldn't open") {
    JournalScreen(problem: .couldNotOpen) {}
        .frame(width: 760, height: 560)
}

#Preview("Already open") {
    JournalScreen(problem: .openElsewhere) {}
        .frame(width: 760, height: 560)
}

#Preview("No place for it") {
    JournalScreen(problem: nil) {}
        .frame(width: 760, height: 560)
}
