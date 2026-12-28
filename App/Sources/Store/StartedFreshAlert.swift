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

    /// Why, said as the change it is rather than a fault, what the
    /// earlier history held, where it and the takes recorded stay, how
    /// to listen to those, and what to do: true of what this version keeps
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
            "This version keeps your practice in a new way, so PracticeKit started a new "
                + "practice history today. \(Self.startsAgain) Your earlier history is kept, set "
                + "aside on this Mac, and your earlier takes stay in your library's folder: click "
                + "Show in Finder and open Songs, a song's folder, then takes and the folder in it. "
                + "Select a take and press Space to listen. Click Add Again at the bottom of the "
                + "window to list your songs. " + Self.addPeople
        case .keptInLibrary:
            "This library holds a practice history from an earlier version, which this "
                + "version can't read: the people who practiced with it, their streaks, goals, "
                + "progress and recorded takes, its setlists, its songs' sections, chords, "
                + "lyrics, key, tempo, tuning and capo, and each person's setup of each song. "
                + "That history "
                + "and its takes stay in this library's folder, but PracticeKit can't show "
                + "them. To practice its songs, import their original song files: click "
                + "Import Songs. Anyone who practiced with it can be added, if they aren't "
                + "already: click the name at the top of the sidebar, then Add a Person."
        }
    }

    /// All that a new practice history starts again: each person's
    /// setup of each song with it, kept in the history from this version.
    private static let startsAgain =
        "Everything starts again: the people who practice here, with their streaks, goals, "
        + "progress and takes; your setlists; each song's sections, chords, lyrics, key, tempo, "
        + "tuning and capo; and each person's setup of it: mix, speed and Key, chord shapes, "
        + "rigs and tab part."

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
                .fixedSize(horizontal: false, vertical: true)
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
