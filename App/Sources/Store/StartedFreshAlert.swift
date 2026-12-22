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
    /// What happened, as the notice's title, said as a sentence: a new
    /// history, after a change of shape; a library's history this
    /// version can't read, which claims no new start, as it is said
    /// whenever such a library is first opened, perhaps long after this
    /// version's history started (a library chosen in Settings, or the
    /// launch after a change of shape's notice).
    fileprivate var title: String {
        switch self {
        case .newShape: "PracticeKit started a new practice history."
        case .keptInLibrary: "PracticeKit can't read this library's practice history."
        }
    }

    /// Why, what the earlier history held, where it and the takes
    /// recorded stay, and what to do: true of what this version keeps
    /// where. A new journal holds one person, named for the Mac's user
    /// (`PeopleModel.load`), with an ID of their own, so takes kept in
    /// each song's folder, inside the library's, by an earlier person's
    /// ID (`TakeFiles.folder(recordedBy:in:)`) are listed for no one; the
    /// rest, setlists and what was set of each song included, were the
    /// earlier journal's. A change of shape sets the journal aside in the
    /// app's own folder on this Mac, and its new history starts at that
    /// open; a library's own journal stays in the library's folder,
    /// wherever that is, and says nothing of this version's history.
    fileprivate var sentence: String {
        switch self {
        case .newShape:
            "This version can't read your earlier practice history, \(Self.startsAgain) "
                + "The earlier history stays on this Mac and its takes stay in the library "
                + "folder they were recorded in, but PracticeKit can't show them again. Click "
                + "Add Again at the bottom of the window to list your songs. " + Self.addPeople
        case .keptInLibrary:
            "This library holds a practice history from an earlier version, which this "
                + "version can't read: the people who practiced with it, their streaks, goals, "
                + "progress and recorded takes, its setlists, and its songs' sections, chords "
                + "and lyrics, and any key, tempo, tuning or capo set for them. That history "
                + "and its takes stay in this library's folder, but PracticeKit can't show "
                + "them. To practice its songs, import their original song files: click "
                + "Import Songs. Anyone who practiced with it can be added, if they aren't "
                + "already: click the name at the top of the sidebar, then Add a Person."
        }
    }

    /// All that a new practice history starts again.
    private static let startsAgain =
        "so PracticeKit started a new practice history today: the people who practice here, "
        + "their streaks, goals, progress and recorded takes, your setlists, and your songs' "
        + "sections, chords and lyrics, and any key, tempo, tuning or capo you set, all start "
        + "again."

    /// After a change of shape, how the people who practice here come
    /// back: the name at the top of the sidebar is the new history's one
    /// person's, the Mac user's, whoever is reading. Not said of a
    /// library's own journal, whose notice may show long after everyone
    /// was added.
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
