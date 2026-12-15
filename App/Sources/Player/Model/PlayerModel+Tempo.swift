import AudioEngine
import Foundation
import Library
import Practice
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

    /// How sure the app is of the tempo, which says a tempo of the song
    /// with "about" while it is estimated (``TempoCertainty``).
    var tempoCertainty: TempoCertainty { isTempoEstimated ? .estimated : .known }

    /// Confirms the tempo as found, saving it with `corrector`, for
    /// `undoManager` to put back.
    func confirmTempo(savingWith corrector: TempoCorrector, undoingWith undoManager: UndoManager?) {
        tempoEditor(savingWith: corrector).change(nil, of: song, undoingWith: undoManager)
    }

    /// Corrects the tempo by `correction`, saving it with `corrector`, which
    /// moves the runs and goals at the old tempo with it, for `undoManager`
    /// to put back.
    func correctTempo(
        _ correction: TempoCorrection, savingWith corrector: TempoCorrector,
        undoingWith undoManager: UndoManager?
    ) {
        tempoEditor(savingWith: corrector).change(correction, of: song, undoingWith: undoManager)
    }

    /// The player's tempo changes, saved with `corrector`.
    private func tempoEditor(savingWith corrector: TempoCorrector) -> TempoEditor {
        if let tempoEditor, tempoEditor.corrector === corrector { return tempoEditor }
        let editor = TempoEditor(corrector: corrector, problems: problems) { [weak self] in
            self?.show($1, of: $0)
        }
        tempoEditor = editor
        return editor
    }

    /// Plays `song` with `info`, as saved.
    private func show(_ info: SongInfo, of song: Song) {
        self.song = Song(
            name: song.name, relativePath: song.relativePath, folder: song.folder,
            stems: song.stems, info: info, coverArt: song.coverArt)
    }
}

/// Slower and Faster, the practice method's steps of speed.
extension PlayerModel {
    /// Slower or Faster, a step of the practice method's tempos at a time.
    func nudgeSpeed(_ nudge: SpeedNudge) {
        speed = nudgedSpeed(nudge)
    }

    /// Whether Slower or Faster moves the speed: not at its slowest or
    /// fastest, where the menu items and the − and + beside a song's
    /// click are disabled.
    func canNudgeSpeed(_ nudge: SpeedNudge) -> Bool {
        nudgedSpeed(nudge) != speed
    }

    private func nudgedSpeed(_ nudge: SpeedNudge) -> Double {
        let fullSpeed = song.info.fullSpeedBPM
        return SongSettings.speed(
            speed, nudged: nudge, stepBPM: AppSettings.rules.tempoUp(forFullSpeed: fullSpeed),
            fullSpeedBPM: fullSpeed)
    }
}
