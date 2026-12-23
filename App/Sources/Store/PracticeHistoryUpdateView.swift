import Journal
import SwiftUI

/// What a page that reads the practice history shows while it is updated
/// for this build (``PracticeHistoryUpdate``): how far the update has
/// come, or, once it failed, that it did and that songs still play, with
/// Try Again; once Try Again failed, saying so, with Check for Updates
/// first where the app has it. The empty state's layout, the bar under
/// its words while the update runs.
struct PracticeHistoryUpdateView: View {
    let state: DerivedFacts.State
    /// Whether the update was begun again by Try Again.
    let triedAgain: Bool
    let tryAgain: () -> Void
    @Environment(\.checkForUpdates) private var checkForUpdates

    /// The symbol of practice history, as the journal screen's.
    private static let symbol = "clock.arrow.circlepath"

    var body: some View {
        switch state {
        case .rebuilding(let progress):
            EmptyStateView(
                title: "Updating Your Practice History…", symbol: Self.symbol,
                message:
                    "This version of PracticeKit sums up your practice a new way, so it's going "
                    + "over everything you've played. Nothing is lost.",
                progress: progress.fraction)
        case .failed:
            EmptyStateView(
                title: "Can't Update Your Practice History", symbol: Self.symbol,
                message: failedSentence, actions: failedButtons)
        }
    }

    /// What is safe and what still works, and what to do: once Try Again
    /// failed, saying so, and that a newer PracticeKit may get past it, as
    /// trying again seldom will.
    private var failedSentence: String {
        let safe = "Nothing you've practiced is lost, and your songs still play from the sidebar."
        guard triedAgain else { return "\(safe) Click Try Again." }
        let newer =
            checkForUpdates == nil
            ? "Installing the newest PracticeKit may fix it."
            : "A newer PracticeKit may fix it: click Check for Updates."
        return "Trying again didn't work. \(newer) \(safe)"
    }

    /// Try Again; once it failed, Check for Updates first, where the app
    /// has it.
    private var failedButtons: [EmptyStateView.Action] {
        guard triedAgain, let checkForUpdates else {
            return [.init(title: "Try Again", shortcut: .defaultAction, perform: tryAgain)]
        }
        return [
            .init(
                title: "Check for Updates…", shortcut: .defaultAction,
                perform: checkForUpdates.check),
            .init(title: "Try Again", perform: tryAgain),
        ]
    }
}

/// A page that reads the practice history, once its update is over:
/// until then, the update's state in its place, under the page's window
/// title.
private struct WaitsForPracticeHistory: ViewModifier {
    let update: PracticeHistoryUpdate
    /// The page's window title.
    let page: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if let state = update.state {
            PracticeHistoryUpdateView(
                state: state, triedAgain: update.triedAgain, tryAgain: update.tryAgain
            )
            .navigationTitle(page)
        } else {
            content
        }
    }
}

extension View {
    /// This page, titled `page` in the window's title, once `update` is
    /// over; the update's state in its place until then.
    func waitsForPracticeHistory(_ update: PracticeHistoryUpdate, page: String) -> some View {
        modifier(WaitsForPracticeHistory(update: update, page: page))
    }
}

// Framed as the window's detail at its smallest: 760 less the sidebar as
// it opens (240).
#Preview("Updating, a third of the way") {
    PracticeHistoryUpdateView(
        state: .rebuilding(DerivedFacts.Progress(done: 1_200, of: 3_600)), triedAgain: false,
        tryAgain: {}
    )
    .frame(width: 520, height: 420)
}

#Preview("Updating, a third of the way, dark") {
    PracticeHistoryUpdateView(
        state: .rebuilding(DerivedFacts.Progress(done: 1_200, of: 3_600)), triedAgain: false,
        tryAgain: {}
    )
    .frame(width: 520, height: 420)
    .preferredColorScheme(.dark)
}

#Preview("Couldn't update") {
    PracticeHistoryUpdateView(state: .failed, triedAgain: false, tryAgain: {})
        .frame(width: 520, height: 420)
}

#Preview("Couldn't update, dark") {
    PracticeHistoryUpdateView(state: .failed, triedAgain: false, tryAgain: {})
        .frame(width: 520, height: 420)
        .preferredColorScheme(.dark)
}

#Preview("Tried again, couldn't update") {
    PracticeHistoryUpdateView(state: .failed, triedAgain: true, tryAgain: {})
        .environment(\.checkForUpdates, CheckForUpdatesAction {})
        .frame(width: 520, height: 420)
}

#Preview("Tried again, couldn't update, no updates") {
    PracticeHistoryUpdateView(state: .failed, triedAgain: true, tryAgain: {})
        .frame(width: 520, height: 420)
}

// The pages that wait, in the window: Debug only, as `OpenLibrary.empty()`
// is.
#if DEBUG
    #Preview("Today, while the practice history updates") {
        mainWindowPreview(
            songs: PreviewLibrary.songs,
            practiceHistory: .rebuilding(DerivedFacts.Progress(done: 40, of: 120)))
    }

    #Preview("Today, once the practice history couldn't update") {
        mainWindowPreview(songs: PreviewLibrary.songs, practiceHistory: .failed)
    }
#endif
