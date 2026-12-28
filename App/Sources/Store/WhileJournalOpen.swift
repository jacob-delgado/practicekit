import Journal
import Library
import SwiftUI

/// A scene's content on the app's journal: `content` while it is open,
/// built anew at each open (``JournalHost/generation``), and the journal
/// screen while it isn't; either's Check for Updates is `updates`'.
/// Shown, it writes the rows of takes that waited for the journal
/// (``TakeRows/writeWaiting()``), saying in the window's notice those it
/// doesn't know the song or recorder of, as a new journal's, with Show in
/// Finder, and carries on any removal of a person under way
/// (``PeopleModel/continueRemovals()``).
struct WhileJournalOpen<Content: View>: View {
    let host: JournalHost
    let updates: AppUpdates
    @ViewBuilder let content: (OpenJournal) -> Content

    var body: some View {
        switch host.state {
        case .open(let opened):
            content(opened)
                .environment(\.checkForUpdates, checkForUpdates)
                .id(host.generation)
                // Once a window shows the journal, not before: a removal
                // the last open left unfinished never holds up the next.
                .task(id: host.generation) {
                    let rows = opened.takeRows
                    if let unlisted = rows.writeWaiting(reportingRefusal: TakeRows.report) {
                        OpenLibrary.current().problems.tell(
                            unlisted.sentence, showing: unlisted.sounds)
                    }
                    opened.people.continueRemovals()
                }
        case .unavailable(let problem, let triedAgain):
            JournalScreen(
                problem: problem, triedAgain: triedAgain, tries: host.tries,
                afterClose: host.afterClose, actions: actions)
        case .noLocation:
            JournalScreen(problem: nil, tries: host.tries, actions: actions)
        }
    }

    private var actions: JournalScreen.Actions {
        JournalScreen.Actions(
            tryAgain: { host.tryAgain() }, showInFinder: { host.showInFinder() },
            checkForUpdates: checkForUpdates?.check,
            startNewJournal: host.offersNewJournal ? { host.startNewJournal() } : nil)
    }

    /// Check for Updates…, where this build can update itself.
    private var checkForUpdates: CheckForUpdatesAction? {
        updates.isAvailable ? CheckForUpdatesAction { updates.check() } : nil
    }
}

#if DEBUG
    #Preview("Not open") {
        WhileJournalOpen(
            host: JournalHost(previewing: .unavailable(.saveFailed(nil), triedAgain: false)),
            updates: AppUpdates(enabled: false)
        ) { _ in
            Text("Open")
        }
        .frame(width: 760, height: 560)
    }
#endif
