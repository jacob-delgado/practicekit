import Analysis
import Audio
import Foundation
import Library
import Observation
import Theory

/// The song's chords in time, as the player shows and edits them: a first
/// draft found from the sound, corrected by the person, kept beside the
/// song.
@MainActor
@Observable
final class ChordLane {
    /// The song's folder, where the chords are kept.
    let folder: URL
    /// The song's name, as a save that failed is said.
    private let name: String
    /// The chords, once found or loaded.
    private(set) var timeline: ChordTimeline?
    /// Whether the lane shows above the waveform (View › Show Chords).
    var isShown = false
    /// Whether a draft is being found now.
    private(set) var isFinding = false
    /// What went wrong finding or removing the chords, while it says
    /// something; a save that failed is said in the window's notice.
    private(set) var problem: String?
    /// The song's beats in seconds, once found, which a draft follows.
    @ObservationIgnored var beats: [Double] = []
    /// The player's reads of the song's files: chords it couldn't read are
    /// never saved over or removed.
    private let reads: SongFileReads

    init(folder: URL, name: String, reads: SongFileReads) {
        self.folder = folder
        self.name = name
        self.reads = reads
    }

    /// Whether the chords may be changed: not while they couldn't be read,
    /// which is said, as a change would erase them.
    private var mayChange: Bool {
        reads.allowsChange(to: ChordTimeline.url(in: folder), .isNotMade)
    }

    /// Reads the chords kept beside the song.
    func read() throws(SongFile.Failure) {
        timeline = try ChordTimeline.load(from: folder)
    }

    /// Finds a first draft from the guitar and bass, replacing what's here:
    /// a removal from the chords it replaces can't be undone on
    /// `undoManager` into it.
    func findDraft(
        stems: StemFiles, key: KeyEstimate?, tuningOffset: Double, undoManager: UndoManager?
    ) async {
        guard !isFinding, mayChange else { return }
        isFinding = true
        defer { isFinding = false }
        let beats = beats
        let guesses: [ChordGuess]
        do {
            guesses = try await Task.detached(priority: .userInitiated) {
                let harmony = try AudioFile.load(stems.url(for: .other))
                let bass = try AudioFile.load(stems.url(for: .bass))
                return ChordFinder.find(
                    harmony: harmony, bass: bass, beats: beats, key: key, tuningOffset: tuningOffset
                )
            }.value
        } catch {
            problem = "The song's stems couldn't be read to find its chords."
            return
        }
        keep(ChordTimeline(changes: guesses.map(Self.change)))
        undoManager?.removeAllActions(withTarget: self)
    }

    /// Names the chord at `index` again.
    func rename(_ index: Int, to chord: Chord) {
        guard var timeline else { return }
        timeline.rename(index, to: chord)
        keep(timeline)
    }

    /// Removes the change at `index`; Edit › Undo Remove Chord, on
    /// `undoManager`, puts back what it took, keeping any change made
    /// since, and Redo removes it again.
    func remove(_ index: Int, undoingWith undoManager: UndoManager?) {
        guard var timeline, timeline.changes.indices.contains(index) else { return }
        let removed = timeline.changes[index]
        let gone = timeline.remove(index)
        keep(timeline)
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
        var timeline = timeline ?? ChordTimeline()
        timeline.putBack(gone)
        keep(timeline)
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
        guard mayChange else { return }
        var timeline = timeline ?? ChordTimeline()
        timeline.add(chord, at: time)
        keep(timeline)
    }

    /// Removes every chord.
    func clear() {
        guard mayChange else { return }
        do {
            try ChordTimeline.remove(from: folder)
            timeline = nil
        } catch {
            problem = "The chords couldn't be removed from beside the song."
        }
    }

    /// Keeps `timeline`, saved beside the song through the window's
    /// notice, which says a save that failed, with Try Again, so Quit asks
    /// before it is lost.
    private func keep(_ timeline: ChordTimeline) {
        self.timeline = timeline
        let folder = folder
        let saved = reads.save("chords", ofSong: name, file: ChordTimeline.url(in: folder)) {
            try timeline.save(to: folder)
        }
        if saved { problem = nil }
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
