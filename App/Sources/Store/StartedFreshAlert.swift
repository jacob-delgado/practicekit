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

    /// Why, all that starts again, where the earlier history and the
    /// takes recorded stay, and what to do: true of what this version
    /// keeps where. A new journal holds one person, named for the Mac's
    /// user (`PeopleModel.load`), with an ID of their own, so takes kept
    /// in each song's folder by an earlier person's ID
    /// (`TakeFiles.folder(recordedBy:in:)`) are listed for no one; the
    /// rest, setlists and what was set of each song included, were the
    /// earlier journal's. A change of shape sets the journal aside in the
    /// app's own folder on this Mac; a library's own journal stays in the
    /// library's folder, wherever that is.
    fileprivate var sentence: String {
        switch self {
        case .newShape:
            "This version can't read your earlier practice history, \(Self.startsAgain) "
                + "The earlier history stays on this Mac and the takes stay in your songs' "
                + "folders, but PracticeKit can't show them again. Click Add Again at the "
                + "bottom of the window to list your songs. " + Self.addPeople
        case .keptInLibrary:
            "This version keeps practice history and songs in a new way, \(Self.startsAgain) "
                + "The earlier history and its takes stay in your library folder, but "
                + "PracticeKit can't show them again. To practice your songs again, import "
                + "their original song files: click Import Songs. " + Self.addPeople
        }
    }

    /// All that a new practice history starts again.
    private static let startsAgain =
        "so PracticeKit started a new practice history today: the people who practice here, "
        + "their streaks, goals, progress and recorded takes, your setlists, and your songs' "
        + "sections, chords and lyrics, and any key, tempo, tuning or capo you set, all start "
        + "again."

    /// How the people who practice here come back: the name at the top
    /// of the sidebar is the new history's one person's, the Mac
    /// user's, whoever is reading.
    private static let addPeople =
        "Anyone else who practices here can be added again: click the name at the top of the "
        + "sidebar, then Add a Person."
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
