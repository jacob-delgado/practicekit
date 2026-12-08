import Foundation
import Library

/// The song's tempo, its full speed: found on import, an estimate until
/// the person says it looks right or corrects it (docs/design.md, *Songs*).
extension PlayerModel {
    /// "92 BPM, estimated" until confirmed, then "92 BPM"; nil when no
    /// tempo was found.
    var tempoLine: String? {
        guard let bpm = song.info.tempoBPM else { return nil }
        let tempo = "\(Int(bpm.rounded())) BPM"
        return song.info.isTempoConfirmed ? tempo : "\(tempo), estimated"
    }

    /// Whether the tempo is as found, neither confirmed nor corrected.
    var isTempoEstimated: Bool {
        song.info.tempoBPM != nil && !song.info.isTempoConfirmed
    }

    /// Confirms the tempo as found, saving it with `corrector`.
    func confirmTempo(savingWith corrector: TempoCorrector?) {
        keep(song.info.confirmingTempo(), savingWith: corrector)
    }

    /// Corrects the tempo by `correction`, saving it with `corrector`, which
    /// moves the runs and goals at the old tempo with it. Nothing for a
    /// correction that needs a tempo the song hasn't got.
    func correctTempo(_ correction: TempoCorrection, savingWith corrector: TempoCorrector?) {
        guard let info = song.info.correctingTempo(correction) else { return }
        keep(info, savingWith: corrector)
    }

    /// Saves `info` with `corrector`, then plays the song with it. One that
    /// can't be saved is said, to try again, and the song stays as it was.
    private func keep(_ info: SongInfo, savingWith corrector: TempoCorrector?) {
        let (song, sections) = (song, sections)
        problems.attempt(.notSaved("\(song.name)'s tempo", of: song.folder)) { [weak self] in
            try corrector?.save(info, for: song, sections: sections)
            self?.song = Song(
                name: song.name, relativePath: song.relativePath, folder: song.folder,
                stems: song.stems, info: info, coverArt: song.coverArt)
        }
    }
}
