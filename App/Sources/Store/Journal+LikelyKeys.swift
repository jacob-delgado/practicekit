import Journal
import Library
import PracticeVocabulary
import Theory

extension Journal {
    /// Each of `songs`' likely key, by its identity, from what the journal
    /// keeps of it: its key heard or chosen, and its chords, worked out
    /// away from the main actor. A song with nothing to go on has none.
    /// A read that fails is said through `problems`, whose Try Again calls
    /// `readAgain`, the screen's own read. Cancelled, as a newer read
    /// takes over, it stops with those worked out so far.
    func likelyKeys(
        of songs: [Song], problems: PersonProblems,
        readAgain: @escaping @MainActor () -> Void
    ) async -> [Song.ID: ModalScale] {
        let evidence = problems.read(.notRead("your songs' keys"), readAgain: readAgain) {
            try keyEvidence(of: Set(songs.map(\.id)))
        }
        return await SongKeyEvidence.likelyKeys(of: evidence ?? [:])
    }
}

/// What a screen's songs' likely keys are read for: the songs, and how
/// many times Try Again asked for them again, so each asks anew.
struct SongKeysAsked: Equatable {
    let songs: [SongID]
    let times: Int
}
