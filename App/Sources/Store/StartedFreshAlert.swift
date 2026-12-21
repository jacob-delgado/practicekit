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

    /// Why, all that starts again, what is still on the Mac, and what to
    /// do: true of what this version keeps where. A new journal holds
    /// one person, named for the Mac's user (`PeopleModel.load`); the
    /// rest, setlists and songs' sections, chords and lyrics included,
    /// were the earlier journal's.
    fileprivate var sentence: String {
        switch self {
        case .newShape:
            "This version can't read your earlier practice history, \(Self.startsAgain) "
                + "Click Add Again at the bottom of the window to list your songs. "
                + Self.addPeople
        case .keptInLibrary:
            "This version keeps practice history and songs in a new way, \(Self.startsAgain) "
                + "To practice your songs again, import their original song files: click "
                + "Import Songs…. " + Self.addPeople
        }
    }

    /// All that a new practice history starts again, and where the
    /// earlier one is.
    private static let startsAgain =
        "so PracticeKit starts a new one today: the people who practice here, their "
        + "streaks, goals and progress, your setlists, and your songs' sections, chords and "
        + "lyrics all start again. The earlier history stays on this Mac, but PracticeKit "
        + "can't show it again."

    /// How the people who practice here come back.
    private static let addPeople =
        "Anyone else who practices here can be added again: click your name at the top of "
        + "the sidebar, then Add a Person…."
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
