import Journal
import SwiftUI

/// What a page that reads the practice history shows while it is updated
/// for this build (``PracticeHistoryUpdate``): how far the update has
/// come, or, once it failed, that it did, with Try Again. The empty
/// state's layout, the bar under its words while the update runs.
struct PracticeHistoryUpdateView: View {
    let state: DerivedFacts.State
    let tryAgain: () -> Void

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
                message:
                    "Your practice history couldn't be updated. Click Try Again. Nothing you've "
                    + "practiced is lost.",
                actions: [.init(title: "Try Again", shortcut: .defaultAction, perform: tryAgain)])
        }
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
            PracticeHistoryUpdateView(state: state, tryAgain: update.update)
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
        state: .rebuilding(DerivedFacts.Progress(done: 1_200, of: 3_600)), tryAgain: {}
    )
    .frame(width: 520, height: 420)
}

#Preview("Updating, a third of the way, dark") {
    PracticeHistoryUpdateView(
        state: .rebuilding(DerivedFacts.Progress(done: 1_200, of: 3_600)), tryAgain: {}
    )
    .frame(width: 520, height: 420)
    .preferredColorScheme(.dark)
}

#Preview("Couldn't update") {
    PracticeHistoryUpdateView(state: .failed, tryAgain: {})
        .frame(width: 520, height: 420)
}

#Preview("Couldn't update, dark") {
    PracticeHistoryUpdateView(state: .failed, tryAgain: {})
        .frame(width: 520, height: 420)
        .preferredColorScheme(.dark)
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
