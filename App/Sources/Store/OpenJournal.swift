import AudioEngine
import Foundation
import Journal
import Library
import SongTempo

/// What one open journal holds for the whole app: the journal, and the
/// models every window, Settings and the menu bar read it through. Made
/// afresh at each open, so nothing of a closed journal is used again.
@MainActor
struct OpenJournal {
    let journal: Journal
    /// Who practices here and who is practicing now, for every window and
    /// Settings: choosing a person in one switches them all.
    let people: PeopleModel
    /// Corrects song tempos for every window, so a correction in one moves
    /// the runs a session in another remembers.
    let tempoCorrector: TempoCorrector
    /// The update of the practice history of whoever practices, for every
    /// window: one update, however many windows show its pages.
    let practiceHistory: PracticeHistoryUpdate
    /// Where each take's row is kept as its sound is saved, or waits for
    /// the next journal: the host's, which outlives this one.
    let takeRows: TakeRows

    /// The models of `journal`, whose failures `library`'s problems say,
    /// each take's row kept through `takeRows`.
    init(_ journal: Journal, on library: OpenLibrary, takeRows: TakeRows) {
        self.journal = journal
        self.takeRows = takeRows
        people = PeopleModel(
            journal: journal, removedTakes: RemovedPeoplesTakes(in: library.location),
            problems: library.problems)
        practiceHistory = PracticeHistoryUpdate(journal: journal)
        people.join(practiceHistory)
        tempoCorrector = TempoCorrector(journal: journal) {
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
        }
        journal.onSongStatusChange = {
            NotificationCenter.default.post(name: .songStatusChanged, object: nil)
        }
    }

    #if DEBUG
        /// A journal in memory on `library`, for a preview, after `setUp`
        /// has written what it shows; nil when it can't be made, which
        /// `library`'s problems say.
        static func preview(
            on library: OpenLibrary, setUp: @escaping (Journal) throws -> Void = { _ in }
        ) -> OpenJournal? {
            var journal: Journal?
            library.problems.attempt(.notSaved("the preview's journal")) {
                let made = try Journal(storage: .inMemory)
                try setUp(made)
                journal = made
            }
            return journal.map { journal in
                let takeRows = TakeRows.onDisk()
                takeRows.opened(journal)
                return OpenJournal(journal, on: library, takeRows: takeRows)
            }
        }
    #endif
}

extension TakeRows {
    /// Rows whose takes' sounds are files in the library, deleted and
    /// looked for there.
    static func onDisk() -> TakeRows {
        TakeRows(
            deleteSound: TakeFiles.deleteSound(at:),
            soundExists: { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) })
    }
}
