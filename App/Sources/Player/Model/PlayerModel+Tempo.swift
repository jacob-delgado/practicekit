import Foundation
import Library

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

    /// Confirms the tempo as found, saving it with `corrector`.
    func confirmTempo(savingWith corrector: TempoCorrector) {
        changeTempo(nil, savingWith: corrector)
    }

    /// Corrects the tempo by `correction`, saving it with `corrector`, which
    /// moves the runs and goals at the old tempo with it.
    func correctTempo(_ correction: TempoCorrection, savingWith corrector: TempoCorrector) {
        changeTempo(correction, savingWith: corrector)
    }

    /// Works out the change from the song's files as saved, then saves it.
    /// Either that can't be done is said, to try again; trying a failed
    /// save again saves the change worked out the first time.
    private func changeTempo(_ correction: TempoCorrection?, savingWith corrector: TempoCorrector) {
        let song = song
        problems.attempt(.notSaved("\(song.name)'s tempo", of: song.folder)) { [weak self] in
            guard let saving = try corrector.saving(correction, for: song) else { return }
            self?.save(saving, with: corrector)
        }
    }

    /// Saves `saving` with `corrector`, then plays the song with its new
    /// info. One that can't be saved is said, and the song stays as it was.
    private func save(_ saving: TempoCorrector.Saving, with corrector: TempoCorrector) {
        let song = saving.song
        problems.attempt(.notSaved("\(song.name)'s tempo", of: song.folder)) { [weak self] in
            try corrector.save(saving)
            self?.song = Song(
                name: song.name, relativePath: song.relativePath, folder: song.folder,
                stems: song.stems, info: saving.info, coverArt: song.coverArt)
        }
    }
}
