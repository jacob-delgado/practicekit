import Metronome

/// The song's own click as the click hand-off (``ClickHandOff``) has it.
extension PlayerModel {
    /// What the renderer plays the click at: its level while on, silent
    /// while off or held.
    var heardClickVolume: Float { isClickHeld ? 0 : songClick.volume }

    /// The song's own click as the hand-off sees it.
    var clickForHandOff: ClickHandOff.Song.Click {
        guard songClick.isOn else { return .off }
        return playsClickWhilePaused && !isPlaying ? .playsOnWhilePaused : .on
    }
}
