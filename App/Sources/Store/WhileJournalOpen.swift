import Journal
import SwiftUI

/// A scene's content on the app's journal: `content` while it is open,
/// built anew at each open (``JournalHost/generation``), and the journal
/// screen while it isn't.
struct WhileJournalOpen<Content: View>: View {
    let host: JournalHost
    @ViewBuilder let content: (OpenJournal) -> Content

    var body: some View {
        switch host.state {
        case .open(let opened):
            content(opened)
                .id(host.generation)
        case .unavailable(let problem):
            JournalScreen(problem: problem, tries: host.tries, tryAgain: host.tryAgain)
        case .noLocation:
            JournalScreen(problem: nil, tries: host.tries, tryAgain: host.tryAgain)
        }
    }
}

#if DEBUG
    #Preview("Not open") {
        WhileJournalOpen(host: JournalHost(previewing: .unavailable(.saveFailed))) { _ in
            Text("Open")
        }
        .frame(width: 760, height: 560)
    }
#endif
