import AudioEngine
import Foundation
import Library
import Practice
import PracticeVocabulary
import SongTempo

/// The song's tempo, its full speed: found on import, an estimate until
/// the person says it looks right or corrects it (docs/design.md, *Songs*).
extension PlayerModel {
    /// "92 BPM, estimated" until confirmed, then "92 BPM"; nil when the
    /// song has no tempo.
    var tempoLine: String? {
        guard let bpm = song.tempo.fullSpeedBPM else { return nil }
        let tempo = "\(bpm) BPM"
        return song.tempo.isConfirmed ? tempo : "\(tempo), estimated"
    }

    /// Whether the song has no tempo while its beats, which may give it
    /// one, are still sought: Song Tempo waits for them, so what it offers
    /// can't change under a person, as the key waits (``KeyLine``).
    var isFindingTempo: Bool {
        song.tempo.bpm == nil && beatSearch == .underWay
    }

    /// Whether the tempo is as found, neither confirmed nor corrected.
    var isTempoEstimated: Bool {
        song.tempo.bpm != nil && !song.tempo.isConfirmed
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
        let editor = TempoEditor(corrector: corrector, problems: problems) { [weak self] tempo in
            self?.show(tempo)
        }
        tempoEditor = editor
        return editor
    }

    /// Plays the song with `tempo`, as saved. Only the tempo changes: the
    /// song an undo hands back was taken as the change was made, and its
    /// bar, kept for everyone since, may be older than what plays.
    private func show(_ tempo: SongTempo) {
        song = song.setting(\.tempo, to: tempo)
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
        let fullSpeed = song.tempo.fullSpeedBPM
        return SongSettings.speed(
            speed, nudged: nudge, stepBPM: PracticeRules().tempoUp(forFullSpeed: fullSpeed),
            fullSpeedBPM: fullSpeed)
    }
}
