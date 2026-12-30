import Analysis
import Audio
import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary
import Theory

/// A person's change to the chords, once the journal kept it, now or by
/// Try Again: what it replaced, which its Undo puts back as it was.
@MainActor
private final class KeptCorrection {
    var replaced: ChordsReplaced?
}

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
    /// How many changes this lane made to the chords the journal keeps,
    /// corrections and Undo or Redo of Find Chords alike, so a draft
    /// refused for chords changed while it was found says who changed
    /// them.
    @ObservationIgnored private var changesHere = 0
    /// Edit › Undo of finding and removing chords, offered while the
    /// song's view shows (`PlayerView`).
    @ObservationIgnored let undo = UndoOffers()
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

    /// Whether there are chords to show: not while unread, never found
    /// or added, or all taken out, by Remove or by Undo.
    var hasChords: Bool { timeline?.changes.isEmpty == false }

    /// Reads the chords the journal keeps; whether it could.
    @discardableResult
    func read() -> Bool {
        let (journal, song) = (journal, song)
        return problems.attempt(.notRead("\(name)'s chords")) { [weak self] in
            self?.chords = .read(try journal.chordTimeline(of: song))
        }
    }

    /// Finds a first draft from the guitar and bass, in place of chords
    /// found before: chords a person changed, found or added, since this
    /// window read them, here as it found or in another window, stay, and
    /// show here, said so by who changed them. Edit › Undo
    /// Find Chords puts back what it replaced while the song shows; a
    /// draft found once it has closed is kept with no Undo, as it
    /// replaced no one's chords.
    func findDraft(stems: StemFiles, key: KeyEstimate?, tuningOffset: Double) async {
        let changed = changesHere
        guard let found = await find(stems: stems, key: key, tuningOffset: tuningOffset) else {
            return
        }
        let (journal, song) = (journal, song)
        keepFound(found, foundAfter: changed) { try journal.keepFoundChords($0, of: song) }
    }

    /// Finds a first draft from the guitar and bass, in place of the
    /// chords here, a person's changes too, as they said it may. Edit ›
    /// Undo Find Chords puts them back. A draft found once the song has
    /// closed is let go, and their chords stay: the question promised
    /// that Undo, which went with the song.
    func findDraftReplacingChanges(
        stems: StemFiles, key: KeyEstimate?, tuningOffset: Double
    ) async {
        let changed = changesHere
        guard let found = await find(stems: stems, key: key, tuningOffset: tuningOffset),
            undo.isOpen
        else { return }
        let (journal, song) = (journal, song)
        keepFound(found, foundAfter: changed) {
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

    /// Names the chord at `index` again; Edit › Undo Rename Chord names
    /// it back.
    func rename(_ index: Int, to chord: Chord) {
        guard timeline != nil else { return }
        correct(undoneAs: "Rename Chord") { $0.rename(index, to: chord) }
    }

    /// Removes the change at `index`; Edit › Undo Remove Chord puts back
    /// what it took.
    func remove(_ index: Int) {
        guard let changes = timeline?.changes, changes.indices.contains(index) else { return }
        correct(undoneAs: "Remove Chord") { $0.remove(index) }
    }

    /// Starts `chord` at `time`; Edit › Undo Add Chord takes it out.
    func add(_ chord: Chord, at time: Double) {
        correct(undoneAs: "Add Chord") { $0.add(chord, at: time) }
    }

    /// Corrects the chords with `change`, as ``correct(_:undoing:)``
    /// does, and offers Edit › Undo `name`, which takes out what it
    /// brought and puts back what it took, keeping any change made since;
    /// offered while undoing, it is the Redo, and `undone` is what the
    /// change it undoes replaced, once kept. So Undo steps back through
    /// every correction here to the draft Find Chords put there, found
    /// again, which Undo Find Chords then replaces.
    private func correct(
        undoneAs name: String, undoing undone: ChordsReplaced? = nil,
        _ change: (inout ChordTimeline) -> Void
    ) {
        guard let (edit, kept) = correct(change, undoing: undone), !edit.isEmpty else { return }
        undo.offer(name) { [weak self] in
            self?.correct(undoneAs: name, undoing: kept.replaced) { $0.undo(edit) }
        }
    }

    /// Keeps `found`, the chords found in the sound once `changed`
    /// changes had been made here, by `keeping`: a draft, in place of
    /// those here, which Edit › Undo Find Chords puts back. Chords a person
    /// changed since, here or in another window, which the journal keeps
    /// over an unasked draft, are read so they show, and the lane says who
    /// changed them; one that couldn't be saved is said in the window's
    /// notice, with Try Again.
    private func keepFound(
        _ found: [ChordTimeline.Change], foundAfter changed: Int,
        by keeping: @escaping @MainActor ([ChordTimeline.Change]) throws -> ChordsReplaced
    ) {
        problems.attempt(.notSaved("\(name)'s chords")) { [weak self] in
            guard let self else { return }
            let replaced: ChordsReplaced
            do {
                replaced = try keeping(found)
            } catch Journal.Failure.chordsChanged {
                read()
                problem =
                    changesHere == changed
                    ? "These chords were changed in another window, so the draft found didn't "
                        + "replace them. Find the chords again to replace them."
                    : "You changed the chords while they were being found, so the draft "
                        + "didn't replace them. Find the chords again to replace them."
                return
            }
            chords = .read(ChordTimeline(changes: found))
            problem = nil
            undo.withdraw()
            offerUndo(of: replaced)
        }
    }

    /// Offers Edit › Undo Find Chords, putting back what `replaced`
    /// replaced; offered while undoing, it is the Redo.
    private func offerUndo(of replaced: ChordsReplaced) {
        undo.offer(Self.findingName) { [weak self] in self?.restore(before: replaced) }
    }

    /// What Edit › Undo and Redo name finding the chords.
    private static let findingName = "Find Chords"

    /// Puts back what `replaced` replaced, then offers the opposite.
    /// Chords changed in another window since stay, show here, and end
    /// Undo and Redo here.
    private func restore(before replaced: ChordsReplaced) {
        let (journal, song) = (journal, song)
        problems.attempt(.notSaved("\(name)'s chords")) { [weak self] in
            // Finished by Try Again rather than by Edit › Undo or Redo, the
            // opposite would be offered as an undo: Undo ends there.
            let isStepping = self?.undo.isStepping ?? false
            let restored: ChordsReplaced
            do {
                restored = try journal.restoreChords(before: replaced, of: song)
            } catch Journal.Failure.chordsChanged {
                guard let self else { return }
                read()
                problem = "These chords were changed in another window, so they stay as they are."
                undo.end()
                return
            }
            guard let self else { return }
            changesHere += 1
            read()
            problem = nil
            if isStepping {
                offerUndo(of: restored)
            } else {
                undo.end()
            }
        }
    }

    /// Corrects the chords with `change` and keeps them in the journal for
    /// everyone, as the Undo of the change that replaced `undone` when
    /// it is one; not until they are read, as keeping the few shown would
    /// remove the rest. What it changed, measured on the chords read
    /// (`JournalRead.correct(_:)`), and how it is kept; nil while unread.
    private func correct(
        _ change: (inout ChordTimeline) -> Void, undoing undone: ChordsReplaced?
    ) -> (ChordTimeline.Edit, KeptCorrection)? {
        if !chords.isRead { read() }
        do {
            let (corrected, edit) = try chords.correct(change)
            return (edit, keep(corrected, undoing: undone))
        } catch {
            // Unread: the read that failed is said in the window's notice,
            // with Try Again, and nothing is kept over the journal's.
            return nil
        }
    }

    /// Keeps `timeline`, as the person corrected it, in the journal for
    /// everyone, counted as this lane's change once saved, now or by Try
    /// Again: as the Undo of the change that replaced `undone`, if one,
    /// read again once kept, so chords back as they were show as they
    /// did, a draft as found. One that couldn't be saved is said in the
    /// window's notice, with Try Again.
    private func keep(
        _ timeline: ChordTimeline, undoing undone: ChordsReplaced?
    )
        -> KeptCorrection
    {
        let (journal, song) = (journal, song)
        let kept = KeptCorrection()
        let isSaved = problems.attempt(.notSaved("\(name)'s chords")) { [weak self] in
            if let undone {
                kept.replaced = try journal.undoCorrection(undone, keeping: timeline, of: song)
                self?.read()
            } else {
                kept.replaced = try journal.correctChords(timeline, of: song)
            }
            self?.changesHere += 1
        }
        if isSaved { problem = nil }
        return kept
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

#if DEBUG
    extension ChordLane {
        /// Shows the lane as it is while a draft is found, for a preview:
        /// nothing is found, and it stays so.
        func previewFinding() {
            isFinding = true
        }
    }
#endif
