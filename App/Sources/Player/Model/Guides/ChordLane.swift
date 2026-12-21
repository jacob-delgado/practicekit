import Analysis
import Audio
import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary
import Theory

/// The song's chords in time, as the player shows and edits them: a first
/// draft found from the sound, corrected by the person, kept in the
/// journal for everyone.
@MainActor
@Observable
final class ChordLane {
    /// The song's identity, which the journal keeps its chords by.
    let song: SongID
    /// The song's name, as a read or save that failed is said.
    private let name: String
    /// The chords as the journal keeps them, once read: none until
    /// found or added. Until read, none are changed, as keeping the rest
    /// would remove them.
    private(set) var chords = JournalRead<ChordTimeline?>.unread
    /// Whether the lane shows above the waveform (View › Show Chords).
    var isShown = false
    /// Whether a draft is being found now.
    private(set) var isFinding = false
    /// What went wrong finding the chords, while it says something; a
    /// read or save that failed is said in the window's notice.
    private(set) var problem: String?
    /// The song's beats in seconds, once found, which a draft follows.
    @ObservationIgnored var beats: [Double] = []
    private let journal: Journal
    private let problems: LibraryProblems

    init(song: SongID, name: String, journal: Journal, problems: LibraryProblems) {
        self.song = song
        self.name = name
        self.journal = journal
        self.problems = problems
    }

    /// The chords, once found or added: nil while there are none yet, or
    /// they weren't read.
    var timeline: ChordTimeline? { chords.value.flatMap(\.self) }

    /// Reads the chords the journal keeps; whether it could.
    @discardableResult
    func read() -> Bool {
        let (journal, song) = (journal, song)
        return problems.attempt(.notRead("\(name)'s chords")) { [weak self] in
            self?.chords = .read(try journal.chordTimeline(of: song))
        }
    }

    /// Finds a first draft from the guitar and bass, in place of chords
    /// found before: chords a person changed, found or added, in another
    /// window since this one read them, stay, and show here. A removal
    /// from the chords it replaces can't be undone on `undoManager` into
    /// it.
    func findDraft(
        stems: StemFiles, key: KeyEstimate?, tuningOffset: Double, undoManager: UndoManager?
    ) async {
        guard let found = await find(stems: stems, key: key, tuningOffset: tuningOffset) else {
            return
        }
        let (journal, song) = (journal, song)
        keepFound(found, undoManager: undoManager) { try journal.keepFoundChords($0, of: song) }
    }

    /// Finds a first draft from the guitar and bass, in place of the
    /// chords here, a person's changes too, as they said it may. A
    /// removal from the chords it replaces can't be undone on
    /// `undoManager` into it.
    func findDraftReplacingChanges(
        stems: StemFiles, key: KeyEstimate?, tuningOffset: Double, undoManager: UndoManager?
    ) async {
        guard let found = await find(stems: stems, key: key, tuningOffset: tuningOffset) else {
            return
        }
        let (journal, song) = (journal, song)
        keepFound(found, undoManager: undoManager) {
            try journal.replaceChords(withFound: $0, of: song)
        }
    }

    /// The chords found in the guitar and bass; nil while a draft is
    /// being found already, while the chords here weren't read, as a draft
    /// kept then would replace chords no one saw, or with stems that
    /// couldn't be read, which `problem` says.
    private func find(
        stems: StemFiles, key: KeyEstimate?, tuningOffset: Double
    ) async -> [ChordTimeline.Change]? {
        guard !isFinding, chords.isRead else { return nil }
        isFinding = true
        defer { isFinding = false }
        let beats = beats
        do {
            let guesses = try await Task.detached(priority: .userInitiated) {
                let harmony = try AudioFile.load(stems.url(for: .other))
                let bass = try AudioFile.load(stems.url(for: .bass))
                return ChordFinder.find(
                    harmony: harmony, bass: bass, beats: beats, key: key, tuningOffset: tuningOffset
                )
            }.value
            return guesses.map(Self.change)
        } catch {
            problem = "The song's stems couldn't be read to find its chords."
            return nil
        }
    }

    /// Names the chord at `index` again.
    func rename(_ index: Int, to chord: Chord) {
        guard timeline != nil else { return }
        correct { $0.rename(index, to: chord) }
    }

    /// Removes the change at `index`; Edit › Undo Remove Chord, on
    /// `undoManager`, puts back what it took, keeping any change made
    /// since, and Redo removes it again.
    func remove(_ index: Int, undoingWith undoManager: UndoManager?) {
        guard let changes = timeline?.changes, changes.indices.contains(index) else { return }
        let removed = changes[index]
        var gone: [ChordTimeline.Change] = []
        guard correct({ gone = $0.remove(index) }) else { return }
        undoManager?.registerUndo(withTarget: self) { lane in
            MainActor.assumeIsolated {
                lane.putBack(gone, removing: removed, undoingWith: undoManager)
            }
        }
        undoManager?.setActionName("Remove Chord")
    }

    private func putBack(
        _ gone: [ChordTimeline.Change], removing removed: ChordTimeline.Change,
        undoingWith undoManager: UndoManager?
    ) {
        guard correct({ $0.putBack(gone) }) else { return }
        // Registered while undoing, it is the redo.
        undoManager?.registerUndo(withTarget: self) { lane in
            MainActor.assumeIsolated {
                guard let index = lane.timeline?.changes.firstIndex(of: removed) else { return }
                lane.remove(index, undoingWith: undoManager)
            }
        }
        undoManager?.setActionName("Remove Chord")
    }

    /// Starts `chord` at `time`.
    func add(_ chord: Chord, at time: Double) {
        correct { $0.add(chord, at: time) }
    }

    /// Keeps `found`, the chords found in the sound, by `keeping`: a
    /// draft, in place of those here. Chords a person changed in another
    /// window since, which the journal keeps over an unasked draft, are
    /// read so they show, and the lane says so; one that couldn't be
    /// saved is said in the window's notice, with Try Again.
    private func keepFound(
        _ found: [ChordTimeline.Change], undoManager: UndoManager?,
        by keeping: @escaping @MainActor ([ChordTimeline.Change]) throws -> Void
    ) {
        problems.attempt(.notSaved("\(name)'s chords")) { [weak self] in
            guard let self else { return }
            do {
                try keeping(found)
            } catch Journal.Failure.chordsChanged {
                read()
                problem =
                    "These chords were changed in another window, so the draft found didn't "
                    + "replace them. Find the chords again to replace them."
                return
            }
            chords = .read(ChordTimeline(changes: found))
            problem = nil
            undoManager?.removeAllActions(withTarget: self)
        }
    }

    /// Corrects the chords with `edit`, none yet starting empty, and keeps
    /// them in the journal for everyone; not until they are read, as
    /// keeping the few shown would remove the rest. Whether it changed
    /// them.
    @discardableResult
    private func correct(_ edit: (inout ChordTimeline) -> Void) -> Bool {
        if !chords.isRead { read() }
        do {
            let corrected = try chords.change { timeline in
                var corrected = timeline ?? ChordTimeline(source: .added)
                edit(&corrected)
                timeline = corrected
            }
            keep(corrected ?? ChordTimeline())
            return true
        } catch {
            // Unread: the read that failed is said in the window's notice,
            // with Try Again, and nothing is kept over the journal's.
            return false
        }
    }

    /// Keeps `timeline`, as the person corrected it, in the journal for
    /// everyone; one that couldn't be saved is said in the window's
    /// notice, with Try Again.
    private func keep(_ timeline: ChordTimeline) {
        let (journal, song) = (journal, song)
        let kept = problems.attempt(.notSaved("\(name)'s chords")) {
            try journal.correctChords(timeline, of: song)
        }
        if kept { problem = nil }
    }

    private static func change(_ guess: ChordGuess) -> ChordTimeline.Change {
        let quality: ChordQuality =
            switch guess.quality {
            case .major: .major
            case .minor: .minor
            case .dominant7: .dominant7
            }
        return ChordTimeline.Change(
            time: guess.start, chord: Chord(root: PitchClass(guess.root), quality: quality))
    }
}
