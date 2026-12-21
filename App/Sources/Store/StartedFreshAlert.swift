import Journal
import SwiftUI

/// The notice that says the journal started afresh, over a main window,
/// once: why, with OK (Return) and Show in Finder. Dismissed in any
/// window, it goes from all of them.
struct StartedFreshAlert: ViewModifier {
    let host: JournalHost

    func body(content: Content) -> some View {
        content.alert(
            host.notice?.title ?? "", isPresented: isPresented, presenting: host.notice
        ) { notice in
            // Return is OK's, as in any Mac alert that only tells.
            Button("OK") {}
                .keyboardShortcut(.defaultAction)
            Button("Show in Finder") { host.showInFinder(notice) }
        } message: { notice in
            Text(notice.sentence)
        }
    }

    private var isPresented: Binding<Bool> {
        Binding {
            host.notice != nil
        } set: { isPresented in
            if !isPresented { host.noticeShown() }
        }
    }
}

extension StartedFreshNotices.Notice {
    /// What happened, as the notice's title: one event, whatever its
    /// cause, said as a sentence.
    fileprivate var title: String { "PracticeKit started a new practice history." }

    /// Why, what is still on the Mac, and what to do: true of what this
    /// version keeps where.
    fileprivate var sentence: String {
        switch self {
        case .newShape:
            "This version can't read your earlier practice history, so everyone's practice "
                + "days, streaks, goals and progress start again from today. Your earlier "
                + "history is kept on this Mac, not deleted. Your songs are still in your "
                + "library: click Add Again at the bottom of the window to list them."
        case .keptInLibrary:
            "This version keeps practice history and songs in a new way, so everyone's "
                + "practice days, streaks, goals and progress start again from today. Your "
                + "earlier history and songs are kept on this Mac, not deleted. Click Import "
                + "Songs to add them again."
        }
    }
}

#if DEBUG
    /// The notice's words in a plain view: an alert presented in a preview
    /// crashes the preview's host.
    @MainActor
    private func startedFreshWords(_ notice: StartedFreshNotices.Notice) -> some View {
        VStack(spacing: 8) {
            Text(notice.title).font(.headline)
            Text(notice.sentence)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(width: 260)
        .padding(20)
    }

    #Preview("After a change of shape") {
        startedFreshWords(
            .newShape(setAside: URL(filePath: "/Journal (earlier version, set aside)")))
    }

    #Preview("A library's own journal") {
        startedFreshWords(.keptInLibrary(URL(filePath: "/Music/PracticeKit")))
    }
#endif
