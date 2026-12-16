import Foundation
import Library
import PracticeVocabulary

/// A player's changes to its song's tempo: each worked out from the song's
/// files as saved, saved with the corrector, shown, and offered to Edit ›
/// Undo, which steps back through them one at a time, and Redo, forward
/// again. What can't be saved is said through `problems`, to try again;
/// trying a failed save again saves the change worked out the first time,
/// even once the player is gone.
@MainActor
public final class TempoEditor {
    /// What saves the changes, shared by every window.
    public let corrector: TempoCorrector
    private let problems: LibraryProblems
    /// Plays the song with the info saved.
    private let show: @MainActor (Song, SongInfo) -> Void
    /// The corrections published by the changes, undos and redos made
    /// here, so Undo and Redo here end only when the song changes
    /// elsewhere.
    private var made: Set<UUID> = []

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

    /// Ends Undo and Redo of the tempo of `song`, once the
    /// event under way is done, when a change of it made elsewhere is among
    /// the corrector's corrections after the first `count`: they couldn't
    /// step back past it.
    public func endUndo(
        ifChangedElsewhereAfter count: Int, ofSong song: SongID, on undoManager: UndoManager?
    ) {
        let since = corrector.corrections.dropFirst(count)
        guard since.contains(where: { $0.song == song && !made.contains($0.id) }) else {
            return
        }
        endUndo(on: undoManager)
    }

    /// Ends Undo and Redo here once the event under way is done.
    private func endUndo(on undoManager: UndoManager?) {
        guard let undoManager else { return }
        // Not at once: actions removed while undoing, or while an event's
        // group is open, leave that group behind, empty, as an Undo that
        // does nothing.
        Task { @MainActor [weak self] in
            guard let self else { return }
            undoManager.removeAllActions(withTarget: self)
        }
    }

    /// Saves `saving`, then plays the song with its new info, and offers
    /// to undo it. One that can't be saved is said, and the song stays as
    /// it was, unless its new tempo was saved without its runs: then it
    /// shows the tempo saved, which the next change starts from, and Undo
    /// of the changes before ends, since it couldn't step back past it.
    private func save(_ saving: TempoCorrector.Saving, undoingWith undoManager: UndoManager?) {
        problems.attempt(Self.problem(of: saving.song)) { [weak self, corrector] in
            guard let self else {
                try corrector.save(saving)
                return
            }
            let saved: TempoCorrector.Saved
            do {
                saved = try noting(saving.info, of: saving.song) { try corrector.save(saving) }
            } catch let partly as LibraryProblems.PartlySaved {
                endUndo(on: undoManager)
                throw partly
            }
            offerUndo(of: saved, on: undoManager)
        }
    }

    /// Edit › Undo Change Song Tempo puts the tempo and the runs back.
    private func offerUndo(of saved: TempoCorrector.Saved, on undoManager: UndoManager?) {
        undoManager?.registerUndo(withTarget: self) { editor in
            editor.undo(saved, on: undoManager)
        }
        undoManager?.setActionName(Self.undoName)
    }

    /// Puts the tempo and runs back as they were before `saved`, then
    /// offers Redo to save it again. One that fails ends Undo and Redo
    /// here: they couldn't step past it.
    private func undo(_ saved: TempoCorrector.Saved, on undoManager: UndoManager?) {
        let song = saved.saving.song
        problems.attempt(Self.problem(of: song)) { [weak self, corrector] in
            guard let self else {
                try Self.unlessChangedSince { try corrector.undo(saved) }
                return
            }
            let undone: TempoCorrector.Undone?
            do {
                undone = try Self.unlessChangedSince {
                    try noting(saved.saving.previous, of: song) { try corrector.undo(saved) }
                }
            } catch {
                endUndo(on: undoManager)
                throw error
            }
            // Finished by Try Again rather than by Edit › Undo, Redo would
            // be registered as an undo.
            guard let undone, undoManager?.isUndoing == true else { return }
            undoManager?.registerUndo(withTarget: self) { editor in
                editor.redo(undone, on: undoManager)
            }
            undoManager?.setActionName(Self.undoName)
        }
    }

    /// Saves an undone change again, as when it was made, then offers to
    /// undo it again. One that fails ends Undo and Redo here: they
    /// couldn't step past it.
    private func redo(_ undone: TempoCorrector.Undone, on undoManager: UndoManager?) {
        let saving = undone.saved.saving
        problems.attempt(Self.problem(of: saving.song)) { [weak self, corrector] in
            guard let self else {
                try Self.unlessChangedSince { try corrector.redo(undone) }
                return
            }
            let saved: TempoCorrector.Saved?
            do {
                saved = try Self.unlessChangedSince {
                    try noting(saving.info, of: saving.song) { try corrector.redo(undone) }
                }
            } catch {
                endUndo(on: undoManager)
                throw error
            }
            guard let saved else { return }
            offerUndo(of: saved, on: undoManager)
        }
    }

    /// Does `work`, which saves `info` for `song`, notes what it published
    /// as made here, then plays the song with `info`. Saved without its
    /// runs, `info` is shown too, since the next change starts from it.
    private func noting<Result>(
        _ info: SongInfo, of song: Song, _ work: () throws -> Result
    ) throws -> Result {
        let published = corrector.corrections.count
        defer { made.formUnion(corrector.corrections.dropFirst(published).map(\.id)) }
        do {
            let result = try work()
            show(song, info)
            return result
        } catch let partly as LibraryProblems.PartlySaved {
            show(song, info)
            throw partly
        }
    }

    /// Does `work`, an undo or a redo, unless the song changed elsewhere a
    /// moment before: that change stands, and there is nothing to do or to
    /// try again.
    @discardableResult
    private static func unlessChangedSince<Result>(
        _ work: () throws -> Result
    ) throws -> Result? {
        do {
            return try work()
        } catch TempoCorrector.Failure.changedSince {
            return nil
        }
    }

    /// What a failure to save `song`'s tempo is said as: a later save of
    /// it replaces an earlier failure, so trying again never undoes a
    /// newer change.
    private static func problem(of song: Song) -> LibraryProblems.Problem {
        .notSaved("\(song.name)'s tempo", of: song.folder)
    }
}
