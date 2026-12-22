import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary

/// Saves a song's tempo, confirmed or corrected, in the journal: one
/// write of its confirmed tempo. Every run and tempo goal on the song
/// keeps its share of full speed, so each reads its BPM anew, for
/// everyone, and a run at half the old tempo is still half speed. The
/// library is then read again, so every window's player, Progress, the
/// Journal and reports measure against the new tempo. Shared with the
/// player through the environment.
@MainActor
@Observable
public final class TempoCorrector {
    /// A change to a song's tempo, worked out from its tempo as saved.
    public struct Saving {
        /// The song whose tempo changes.
        public let song: Song
        /// The song's tempo as it was saved before.
        public let previous: SongTempo
        /// The tempo saved.
        public let tempo: SongTempo
    }

    /// A change to a song's tempo saved or undone, for every window to
    /// read the song again, and for an undo of an older change of the song
    /// to go, as what it would put back is gone.
    public struct Correction: Equatable {
        /// Tells one change from the next, of the same song and tempos.
        public let id = UUID()
        /// The song changed.
        public let song: SongID
    }

    /// Every change of a song's tempo published, oldest first: each saved
    /// or undone. Only ever added to.
    public private(set) var corrections: [Correction] = []

    /// Each song's changes that Undo can put back, oldest
    /// first: the last one, and once it is undone the one before it.
    @ObservationIgnored private var undoable: [SongID: [UUID]] = [:]
    /// Each song's undos that Redo can save again, the last
    /// undone last. Any other change of the song ends them.
    @ObservationIgnored private var redoable: [SongID: [UUID]] = [:]

    /// Why a tempo couldn't be saved.
    public enum Failure: Error {
        /// The correction needs a tempo the song, as saved, hasn't got.
        case noTempoToCorrect
        /// The song's tempo changed since, so an undo or redo of an older
        /// change has nothing left to put back.
        case changedSince
    }

    /// A tempo saved, for Undo to put back.
    public struct Saved {
        /// The change saved.
        public let saving: Saving
        /// The change published for it.
        public let correction: Correction
    }

    /// A tempo change undone, for Redo to save again.
    public struct Undone {
        /// The change undone.
        public let saved: Saved
        /// The change published for the undo.
        public let correction: Correction
    }

    @ObservationIgnored private let journal: Journal
    /// Says a song's tempo changed, for every window to read the library
    /// again.
    @ObservationIgnored private let announce: @MainActor () -> Void

    /// Corrects tempos in `journal`. `announce` is told of each change.
    public init(journal: Journal, announce: @escaping @MainActor () -> Void = {}) {
        self.journal = journal
        self.announce = announce
    }

    /// `song`'s tempo corrected by `correction`, or confirmed as it is when
    /// nil, from its tempo as saved now: another window may have changed
    /// it since `song` was read.
    public func saving(_ correction: TempoCorrection?, for song: Song) throws -> Saving {
        guard let saved = try journal.songs(withIDs: [song.id])[song.id]?.tempo else {
            throw Journal.Failure.songUnknown
        }
        guard let correction else {
            return Saving(song: song, previous: saved, tempo: saved.confirming())
        }
        guard let corrected = saved.correcting(correction) else {
            throw Failure.noTempoToCorrect
        }
        return Saving(song: song, previous: saved, tempo: corrected)
    }

    /// What a correction of `song`'s tempo changes as it reads, said
    /// before one is chosen: everyone's best clean run on it, and how many
    /// runs and tempo goals read anew. Counted in parts with the app free
    /// between them, so a run kept meanwhile may be counted in part: the
    /// figures guide the choice, and saving one reads none of them.
    public struct Moves: Equatable {
        /// The best clean run's share of full speed; nil with no clean
        /// run.
        public let bestCleanSpeed: Double?
        /// The runs with a speed, and the tempo goals kept as one.
        public let moved: Int

        /// `moved` runs and goals, the best clean one at `bestCleanSpeed`.
        public init(bestCleanSpeed: Double?, moved: Int) {
            self.bestCleanSpeed = bestCleanSpeed
            self.moved = moved
        }
    }

    /// What a correction of `song`'s tempo changes.
    public func moves(ofSong song: Song) async throws -> Moves {
        let read = try await journal.tempoMoves(ofSong: song.id) {
            await Task.yield()
            try Task.checkCancellation()
        }
        return Moves(bestCleanSpeed: read.bestCleanSpeed, moved: read.moved)
    }

    /// Saves `saving`, the song's confirmed tempo. Undo can put the change
    /// back (``undo(_:)``), and Redo of the song's changes undone before
    /// ends.
    @discardableResult
    public func save(_ saving: Saving) throws -> Saved {
        let saved = try saveChange(saving)
        noteSaved(saved, redoing: nil)
        return saved
    }

    /// Saves `saving` as ``save(_:)`` says, but for Undo and Redo.
    private func saveChange(_ saving: Saving) throws -> Saved {
        try journal.confirmTempo(saving.tempo.confirmedBPM, ofSong: saving.song.id)
        return Saved(saving: saving, correction: publish(Correction(song: saving.song.id)))
    }
}

/// Undo and Redo: each song's changes put back one at a time, and saved
/// again.
extension TempoCorrector {
    /// Puts `saved`'s song back at the tempo it had, estimated again if it
    /// was. The song's last change standing can be undone, and then the
    /// one before it: once the song changed otherwise since,
    /// ``Failure/changedSince``. Redo saves the change again
    /// (``redo(_:)``).
    public func undo(_ saved: Saved) throws -> Undone {
        let song = saved.saving.song.id
        guard undoable[song]?.last == saved.correction.id else { throw Failure.changedSince }
        try journal.confirmTempo(saved.saving.previous.confirmedBPM, ofSong: song)
        let correction = publish(Correction(song: song))
        undoable[song]?.removeLast()
        redoable[song, default: []].append(correction.id)
        return Undone(saved: saved, correction: correction)
    }

    /// Saves the change `undone` put back again, as ``save(_:)`` does.
    /// The song's last undo can be redone, and then the one before it:
    /// once the song changed otherwise since, ``Failure/changedSince``.
    @discardableResult
    public func redo(_ undone: Undone) throws -> Saved {
        let song = undone.saved.saving.song.id
        guard redoable[song]?.last == undone.correction.id else { throw Failure.changedSince }
        let saved = try saveChange(undone.saved.saving)
        noteSaved(saved, redoing: undone)
        return saved
    }

    /// Offers `saved` to Undo. Redoing `undone` takes it off Redo; any
    /// other change of the song ends Redo.
    private func noteSaved(_ saved: Saved, redoing undone: Undone?) {
        let song = saved.saving.song.id
        if let undone, redoable[song]?.last == undone.correction.id {
            redoable[song]?.removeLast()
        } else {
            redoable[song] = nil
        }
        undoable[song, default: []].append(saved.correction.id)
    }

    /// Says a song's tempo changed: every window reads the library again.
    @discardableResult
    private func publish(_ correction: Correction) -> Correction {
        announce()
        corrections.append(correction)
        return correction
    }
}
