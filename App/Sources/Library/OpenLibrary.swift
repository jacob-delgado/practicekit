import Foundation
import Journal
import Library
import Practice

/// The library the app has open and its journal: one for every window and
/// Settings, so a person added in Settings is the same record the window's
/// person menu reads.
@MainActor
final class OpenLibrary {
    let location: LibraryLocation
    /// The journal, or nil when it couldn't be opened (``problems`` says so).
    let journal: Journal?
    /// What couldn't be done with the journal, said in every window.
    let problems = JournalProblems()

    private static var open: OpenLibrary?

    private init(location: LibraryLocation) {
        self.location = location
        do {
            journal = try Journal(url: Journal.url(inLibrary: location.folder))
        } catch {
            journal = nil
            problems.noteNotOpened()
        }
        if let journal { tidy(journal) }
    }

    /// What opening the journal puts right from earlier versions and runs.
    private func tidy(_ journal: Journal) {
        // Chord changes drilled before chords were respelled keep counting.
        problems.attempt(.notSaved("your chord changes' new spellings")) {
            try journal.renameChanges(ChordChange.respelled)
        }
        // A session left open when the app quit or crashed ends as
        // interrupted, keeping what was practiced. Only those started
        // before this opening, even when tried again later: no window has
        // started one yet.
        let opened = Date.now
        problems.attempt(.notSaved("the session left open when PracticeKit last quit")) {
            try journal.endUnfinishedSessions(startedBefore: opened)
        }
    }

    /// The library chosen now, opened once and reused until the folder
    /// changes in Settings.
    static func current() -> OpenLibrary {
        let location = LibraryModel.currentLocation()
        if let open, open.location == location { return open }
        let library = OpenLibrary(location: location)
        open = library
        return library
    }
}
