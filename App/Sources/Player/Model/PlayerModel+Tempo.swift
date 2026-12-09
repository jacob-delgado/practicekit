import Foundation
import Library
import SongTempo

/// The song's tempo, its full speed: found on import, an estimate until
/// the person says it looks right or corrects it (docs/design.md, *Songs*).
extension PlayerModel {
    /// "92 BPM, estimated" until confirmed, then "92 BPM"; nil when no
    /// tempo was found.
    var tempoLine: String? {
        guard let bpm = song.info.fullSpeedBPM else { return nil }
        let tempo = "\(bpm) BPM"
        return song.info.isTempoConfirmed ? tempo : "\(tempo), estimated"
    }

    /// Whether the tempo is as found, neither confirmed nor corrected.
    var isTempoEstimated: Bool {
        song.info.tempoBPM != nil && !song.info.isTempoConfirmed
    }

    /// Confirms the tempo as found, saving it with `corrector`, for
    /// `undoManager` to put back.
    func confirmTempo(savingWith corrector: TempoCorrector, undoingWith undoManager: UndoManager?) {
        changeTempo(nil, savingWith: corrector, undoingWith: undoManager)
    }

    /// Corrects the tempo by `correction`, saving it with `corrector`, which
    /// moves the runs and goals at the old tempo with it, for `undoManager`
    /// to put back.
    func correctTempo(
        _ correction: TempoCorrection, savingWith corrector: TempoCorrector,
        undoingWith undoManager: UndoManager?
    ) {
        changeTempo(correction, savingWith: corrector, undoingWith: undoManager)
    }

    /// Works out the change from the song's files as saved, then saves it.
    /// Either that can't be done is said, to try again; trying a failed
    /// save again saves the change worked out the first time, even once
    /// the song is closed.
    private func changeTempo(
        _ correction: TempoCorrection?, savingWith corrector: TempoCorrector,
        undoingWith undoManager: UndoManager?
    ) {
        let song = song
        problems.attempt(.notSaved("\(song.name)'s tempo", of: song.folder)) { [weak self] in
            let saving = try corrector.saving(correction, for: song)
            guard let self else {
                try corrector.save(saving)
                return
            }
            save(saving, with: corrector, undoingWith: undoManager)
        }
    }

    /// Saves `saving` with `corrector`, then plays the song with its new
    /// info, and offers to undo it. One that can't be saved is said, and
    /// the song stays as it was, unless its new tempo was saved without its
    /// runs: then it shows the tempo saved, which the next change starts
    /// from.
    private func save(
        _ saving: TempoCorrector.Saving, with corrector: TempoCorrector,
        undoingWith undoManager: UndoManager?
    ) {
        let song = saving.song
        problems.attempt(.notSaved("\(song.name)'s tempo", of: song.folder)) { [weak self] in
            let saved: TempoCorrector.Saved
            do {
                saved = try corrector.save(saving)
            } catch let partly as LibraryProblems.PartlySaved {
                self?.show(saving.info, of: song)
                throw partly
            }
            self?.show(saving.info, of: song)
            self?.offerUndo(of: saved, with: corrector, on: undoManager)
        }
    }

    /// Edit › Undo Change Song Tempo puts the tempo and the runs back;
    /// Redo saves the change again.
    private func offerUndo(
        of saved: TempoCorrector.Saved, with corrector: TempoCorrector, on undoManager: UndoManager?
    ) {
        tempoUndoable = saved.correction.id
        undoManager?.registerUndo(withTarget: self) { model in
            model.undo(saved, with: corrector, on: undoManager)
        }
        undoManager?.setActionName(Self.undoTempoName)
    }

    /// Puts the tempo and runs back as they were before `saved`, then
    /// offers to save it again.
    private func undo(
        _ saved: TempoCorrector.Saved, with corrector: TempoCorrector, on undoManager: UndoManager?
    ) {
        let song = saved.saving.song
        problems.attempt(.notSaved("\(song.name)'s tempo", of: song.folder)) { [weak self] in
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
                self?.show(saved.saving.previous, of: song)
                throw partly
            }
            guard let self else { return }
            show(saved.saving.previous, of: song)
            tempoUndoable = undone.correction.id
            undoManager?.registerUndo(withTarget: self) { model in
                model.redo(undone, with: corrector, on: undoManager)
            }
            undoManager?.setActionName(Self.undoTempoName)
        }
    }

    /// Saves an undone change again, as when it was made, unless the
    /// song's tempo changed since.
    private func redo(
        _ undone: TempoCorrector.Undone, with corrector: TempoCorrector,
        on undoManager: UndoManager?
    ) {
        guard corrector.isLatest(undone.correction) else { return }
        save(undone.saved.saving, with: corrector, undoingWith: undoManager)
    }

    /// What Edit › Undo and Redo name a change to the song's tempo.
    static let undoTempoName = "Change Song Tempo"

    /// Plays `song` with `info`, as saved.
    private func show(_ info: SongInfo, of song: Song) {
        self.song = Song(
            name: song.name, relativePath: song.relativePath, folder: song.folder,
            stems: song.stems, info: info, coverArt: song.coverArt)
    }
}
