import Metronome

/// The song's own click as the click hand-off (``ClickHandOff``) has it.
extension PlayerModel {
    /// What the renderer plays the click at: its level while on, silent
    /// while off or held.
    var heardClickVolume: Float { isClickHeld ? 0 : songClick.volume }

    /// "about 92 BPM, ": the tempo the song's own click plays at now, at
    /// its speed, about, as it follows the band where it drifts.
    var aboutClickTempo: String {
        clickTempoBPM.map { "about \($0) BPM, " } ?? ""
    }

    /// What to know of the song's click's tempo, as the bar and the
    /// player's click switch both say it: "; the song's tempo is 104" when
    /// the click can't play the tempo confirmed, or "; tempo not checked"
    /// until it is confirmed (Song Tempo).
    var clickTempoCaveat: String {
        guard song.info.isTempoConfirmed else { return "; tempo not checked" }
        // At a slower speed the two can round to one number: then it says
        // nothing more.
        guard let missed = tempoTheClickMisses, missed != clickTempoBPM else { return "" }
        return "; the song's tempo is \(missed)"
    }

    /// The song's own click as the hand-off sees it.
    var clickForHandOff: ClickHandOff.Song.Click {
        guard songClick.isOn else { return .off }
        return playsClickWhilePaused && !isPlaying ? .playsOnWhilePaused : .on
    }
}
