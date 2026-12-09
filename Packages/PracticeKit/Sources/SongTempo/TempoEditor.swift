import Foundation
import Library

/// A player's changes to its song's tempo: each worked out from the song's
/// files as saved, saved with the corrector, shown, and offered to Edit ›
/// Undo and Redo. What can't be saved is said through `problems`, to try
/// again; trying a failed save again saves the change worked out the first
/// time, even once the player is gone.
@MainActor
public final class TempoEditor {
    /// What saves the changes, shared by every window.
    public let corrector: TempoCorrector
    private let problems: LibraryProblems
    /// Plays the song with the info saved.
    private let show: @MainActor (Song, SongInfo) -> Void
    /// The change Undo or Redo here would act on; nil before any.
    private var undoable: UUID?

    /// What Edit › Undo and Redo name a change to the song's tempo.
    public static let undoName = "Change Song Tempo"

    /// Changes tempos with `corrector`, saying what fails through
    /// `problems`, and plays each song with its info as saved by `show`.
    public init(
        corrector: TempoCorrector, problems: LibraryProblems,
        show: @escaping @MainActor (Song, SongInfo) -> Void
    ) {
        self.corrector = corrector
        self.problems = problems
        self.show = show
    }

    /// Changes `song`'s tempo by `correction`, or confirms it as found
    /// when nil, moving the runs and goals at the old tempo with it, for
    /// `undoManager` to put back.
    public func change(
        _ correction: TempoCorrection?, of song: Song, undoingWith undoManager: UndoManager?
    ) {
        problems.attempt(Self.problem(of: song)) { [weak self, corrector] in
            let saving = try corrector.saving(correction, for: song)
            guard let self else {
                try corrector.save(saving)
                return
            }
            save(saving, undoingWith: undoManager)
        }
    }

    /// Ends Undo and Redo of the tempo of the song at `path` when
    /// `correction`, just published, is a change of it made elsewhere:
    /// what they would put back is gone.
    public func endUndo(
        after correction: TempoCorrector.Correction?, ofSong path: String,
        on undoManager: UndoManager?
    ) {
        guard let correction, correction.songPath == path, correction.id != undoable else {
            return
        }
        undoManager?.removeAllActions(withTarget: self)
    }

    /// Saves `saving`, then plays the song with its new info, and offers
    /// to undo it. One that can't be saved is said, and the song stays as
    /// it was, unless its new tempo was saved without its runs: then it
    /// shows the tempo saved, which the next change starts from.
    private func save(_ saving: TempoCorrector.Saving, undoingWith undoManager: UndoManager?) {
        let song = saving.song
        problems.attempt(Self.problem(of: song)) { [weak self, corrector] in
            let saved: TempoCorrector.Saved
            do {
                saved = try corrector.save(saving)
            } catch let partly as LibraryProblems.PartlySaved {
                self?.show(song, saving.info)
                throw partly
            }
            self?.show(song, saving.info)
            self?.offerUndo(of: saved, on: undoManager)
        }
    }

    /// Edit › Undo Change Song Tempo puts the tempo and the runs back;
    /// Redo saves the change again.
    private func offerUndo(of saved: TempoCorrector.Saved, on undoManager: UndoManager?) {
        undoable = saved.correction.id
        undoManager?.registerUndo(withTarget: self) { editor in
            editor.undo(saved, on: undoManager)
        }
        undoManager?.setActionName(Self.undoName)
    }

    /// Puts the tempo and runs back as they were before `saved`, then
    /// offers to save it again.
    private func undo(_ saved: TempoCorrector.Saved, on undoManager: UndoManager?) {
        let song = saved.saving.song
        problems.attempt(Self.problem(of: song)) { [weak self, corrector] in
            let undone: TempoCorrector.Undone
            do {
                undone = try corrector.undo(saved)
            } catch TempoCorrector.Failure.changedSince {
                // Changed again elsewhere a moment before: that change
                // stands, and there is nothing to undo or to try again.
                return
            } catch let partly as LibraryProblems.PartlySaved {
                // The tempo is put back, its runs not yet: the song plays
                // at the tempo saved, which the next change starts from.
                self?.show(song, saved.saving.previous)
                throw partly
            }
            guard let self else { return }
            show(song, saved.saving.previous)
            undoable = undone.correction.id
            undoManager?.registerUndo(withTarget: self) { editor in
                editor.redo(undone, on: undoManager)
            }
            undoManager?.setActionName(Self.undoName)
        }
    }

    /// Saves an undone change again, as when it was made, unless the
    /// song's tempo changed since.
    private func redo(_ undone: TempoCorrector.Undone, on undoManager: UndoManager?) {
        guard corrector.isLatest(undone.correction) else { return }
        save(undone.saved.saving, undoingWith: undoManager)
    }

    /// What a failure to save `song`'s tempo is said as: a later save of
    /// it replaces an earlier failure, so trying again never undoes a
    /// newer change.
    private static func problem(of song: Song) -> LibraryProblems.Problem {
        .notSaved("\(song.name)'s tempo", of: song.folder)
    }
}
