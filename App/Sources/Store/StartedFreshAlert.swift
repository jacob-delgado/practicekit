import Journal
import PracticeVocabulary
import SwiftUI

/// The notice that says the journal started afresh, over a main window,
/// once: what changed, in a few lines, with OK (Return) and Show in
/// Finder; all that started again is in Help › What Started Again
/// (``StartedAgainView``), which lasts. Dismissed in any window, it goes
/// from all of them.
struct StartedFreshAlert: ViewModifier {
    let host: JournalHost

    func body(content: Content) -> some View {
        content.alert(
            host.notice?.title ?? "", isPresented: isPresented, presenting: host.notice
        ) { _ in
            // Return is OK's, as in any Mac alert that only tells.
            Button("OK") {}
                .keyboardShortcut(.defaultAction)
            Button("Show in Finder") { host.showLibraryInFinder() }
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

/// A paragraph of what started again: words, or steps taken in turn.
enum AccountParagraph: Hashable {
    case words(String)
    case steps([String])
}

extension StartedFreshNotices.Notice {
    /// What happened, as the notice's title, said as a sentence and as
    /// the change it is, not a fault: a new history, after a change of
    /// shape; a library's history from an earlier version, which claims no
    /// new start, as it is said whenever such a library is first opened,
    /// perhaps long after this version's history started (a library
    /// chosen in Settings, or the launch after a change of shape's
    /// notice).
    var title: String {
        switch self {
        case .newShape: "PracticeKit started a new practice history."
        case .keptInLibrary: "This library's practice history is from an earlier PracticeKit."
        }
    }

    /// What changed, in a few lines (HIG, *Alerts*): what starts again,
    /// where the earlier takes are, what to do, and where the rest is
    /// said. A library's own journal is 0.4.0's, whose song folders are
    /// named by title, so its takes are found by the song's name.
    fileprivate var sentence: String {
        switch self {
        case .newShape:
            "This version keeps practice in a new way, so streaks, goals, people, setlists, "
                + "and each song's details and setup start again, as do each person's "
                + "settings, \(Self.missedFirst). Your earlier takes stay in your library: "
                + "click Show in Finder to find them. To list your songs, choose File › Add "
                + "Songs Again. \(Self.saysMore)"
        case .keptInLibrary:
            "This version keeps practice in a new way, so streaks, goals, people, setlists, "
                + "and each song's details and how it was set up start again, as do the "
                + "settings chosen then, \(Self.missedFirst). Its takes stay in each song's "
                + "folder: click Show in Finder to find them. To practice its songs, choose "
                + "File › Import Songs. \(Self.saysMore)"
        }
    }

    /// The settings that, started again, would look broken: a tuner
    /// deaf on the wrong input, a page turner doing nothing.
    private static let missedFirst = "including the guitar input and pedals"

    /// Where all that started again is said, for as long as it holds.
    private static let saysMore = "Help › What Started Again says more."

    /// All that started again, where it stays, how to listen to the takes
    /// recorded before, and what to do: true of what this version keeps
    /// where, in short paragraphs, the listening as numbered steps, each
    /// folder between the library's and a take named, as Show in Finder
    /// opens the library's folder itself. A new journal holds one person,
    /// named for the Mac's user (`PeopleModel.load`), with an ID of their
    /// own, so takes kept in each song's folder by an earlier person's ID
    /// (`TakeFiles.folder(recordedBy:in:)`) are listed for no one; the
    /// rest, setlists and what was set of each song included, were the
    /// earlier journal's. A change of shape sets the journal aside in the
    /// app's own folder on this Mac; a library's own journal stays in the
    /// library's folder, wherever that is, and says nothing of this
    /// version's history. The ways to list songs again and to import them
    /// are the File menu's, as the page is read later, in a window of its
    /// own, once the main window's notice may be gone.
    var account: [AccountParagraph] {
        switch self {
        case .newShape:
            [
                .words(
                    "This version keeps practice in a new way, so PracticeKit started a new "
                        + "practice history. Everything starts again: the people who practice "
                        + "here, with their streaks, goals, progress and takes; your setlists; "
                        + "each song's sections, chords, lyrics, key, tempo, tuning and capo; and "
                        + "each person's setup of it: \(Self.setup)."),
                .words(
                    "Each person's settings are their own now, and start at their defaults. "
                        + Self.whereToSetThem),
                .words(
                    "Your earlier history is kept, set aside on this Mac. Your earlier takes stay "
                        + "in your library's folder. To listen to one:"),
                .steps([
                    "Click Show in Finder below.",
                    "Open Songs, then a song's folder, named by a long code rather than its title.",
                    "Open takes, then a folder in it: there's one for each person who recorded.",
                    "Select a take and press Space.",
                ]),
                .words("To list your songs, choose File › Add Songs Again in the main window."),
                .words(
                    "Anyone else who practices here can be added again: click the name at the "
                        + "top of the sidebar, then Add a Person."),
            ]
        case .keptInLibrary:
            [
                .words(
                    "This library holds a practice history from an earlier PracticeKit, which "
                        + "this version can't read: the people who practiced with it, their "
                        + "streaks, goals, progress and recorded takes, its setlists, its songs' "
                        + "sections, chords, lyrics, key, tempo, tuning and capo, and how each "
                        + "song was set up: \(Self.setup). The settings chosen in that "
                        + "PracticeKit aren't read either."),
                .words("Each person's settings are their own now. " + Self.whereToSetThem),
                .words(
                    "That history and its takes stay in this library's folder. To listen to a "
                        + "take:"),
                .steps([
                    "Click Show in Finder below.",
                    "Open a song's folder, named by its title.",
                    "Open takes, then a folder in it: there's one for each person who recorded.",
                    "Select a take and press Space.",
                ]),
                .words(
                    "To practice its songs, import their original song files: choose File › "
                        + "Import Songs in the main window."),
                .words(
                    "Anyone who practiced with it can be added, if they aren't already: click "
                        + "the name at the top of the sidebar, then Add a Person."),
            ]
        }
    }

    /// A song's setup, as the player keeps it.
    private static let setup = SongSettings.eachPersonsSetup

    /// Where each setting a person would miss first is set again, named
    /// as Settings and Play name them: a new journal keeps no one's from
    /// before.
    private static let whereToSetThem =
        "Choose the guitar input and the appearance in Settings › General, the pitch of A in "
        + "Settings › Advanced and what each pedal does in Settings › Pedals, and set up rigs A "
        + "to D on Play."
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
        startedFreshWords(.newShape)
    }

    #Preview("A library's own journal") {
        startedFreshWords(.keptInLibrary)
    }
#endif
