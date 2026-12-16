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
            // Return is OK's, as in any Mac alert that only tells. Escape
            // isn't: a cancel button's Escape gives way to the default's
            // Return, and without it Return would be Show in Finder's.
            Button("OK", role: .cancel) {}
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
            "This version can't read your earlier practice history, so everyone starts again. "
                + "Your earlier history is kept on this Mac, not deleted. Your songs are still "
                + "in your library."
        case .keptInLibrary:
            "This version keeps practice history and songs in a new way, so everyone starts "
                + "again. Your earlier history and songs are kept on this Mac, not deleted. "
                + "Import your songs again to practice them."
        }
    }
}

#if DEBUG
    #Preview("After a change of shape") {
        Color.clear
            .modifier(
                StartedFreshAlert(
                    host: JournalHost(
                        previewing: .noLocation,
                        notice: .newShape(
                            setAside: URL(filePath: "/Journal (earlier version, set aside)"))))
            )
            .frame(width: 760, height: 560)
    }

    #Preview("A library's own journal") {
        Color.clear
            .modifier(
                StartedFreshAlert(
                    host: JournalHost(
                        previewing: .noLocation,
                        notice: .keptInLibrary(URL(filePath: "/Music/PracticeKit"))))
            )
            .frame(width: 760, height: 560)
    }
#endif
