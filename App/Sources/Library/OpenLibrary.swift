import AudioEngine
import Foundation
import Journal
import Library
import Practice
import SongTempo

/// The library the app has open and its journal: one for every window and
/// Settings, so a person added in Settings is the same record the window's
/// person menu reads.
@MainActor
final class OpenLibrary {
    let location: LibraryLocation
    /// The journal, or nil when it couldn't be opened (``problems`` says so).
    let journal: Journal?
    /// What couldn't be done with the journal, said in every window.
    let problems = LibraryProblems()
    /// Who practices here and who is practicing now, for every window and
    /// Settings: choosing a person in one switches them all. Kept with the
    /// journal it reads, so another library folder brings its own. Made
    /// when first asked for, so a preview's people are in the journal first.
    private(set) lazy var people = PeopleModel(
        journal: journal, removedTakes: RemovedPeoplesTakes(in: location), problems: problems)
    /// Corrects song tempos for every window, so a correction in one moves
    /// the runs a session in another remembers.
    let tempoCorrector: TempoCorrector

    private static var open: OpenLibrary?

    private init(location: LibraryLocation) {
        self.location = location
        do {
            journal = try Journal(url: Journal.url(inLibrary: location.folder))
        } catch {
            journal = nil
            problems.noteNotOpened()
        }
        tempoCorrector = TempoCorrector(journal: journal) {
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
        }
        if let journal { tidy(journal) }
        #if DEBUG
            if let journal {
                problems.attempt(.notSaved("the test's passed scales")) {
                    try UITestScales.passIfAsked(in: journal, on: .now)
                }
                problems.attempt(.notSaved("the test's practice yesterday")) {
                    try UITestHistory.practiceIfAsked(in: journal, on: .now)
                }
            }
            UITestPeople.addIfAsked(to: people)
            UITestLibrary.writeUnplayableTakes(recordedBy: people.current?.id)
        #endif
    }

    /// What opening the journal puts right from earlier versions and runs.
    private func tidy(_ journal: Journal) {
        // Chord changes drilled before chords were respelled keep counting.
        problems.attempt(.notTidied("your chord changes' new spellings")) {
            try journal.renameChanges(ChordChange.respelled)
        }
        // A session left open when the app quit or crashed ends as
        // interrupted, keeping what was practiced. Only those started
        // before this opening, even when tried again later: no window has
        // started one yet.
        let opened = Date.now
        problems.attempt(.notTidied("the session left open when PracticeKit last quit")) {
            try journal.endUnfinishedSessions(startedBefore: opened)
        }
    }

    #if DEBUG
        /// A new, empty library in a temporary folder, for a preview: opening
        /// a library tidies its journal, so a preview must never open the
        /// person's own.
        static func empty() -> OpenLibrary {
            let folder = FileManager.default.temporaryDirectory.appending(
                path: "PracticeKit Preview \(UUID().uuidString)", directoryHint: .isDirectory)
            return OpenLibrary(location: LibraryLocation(folder: folder))
        }
    #endif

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
