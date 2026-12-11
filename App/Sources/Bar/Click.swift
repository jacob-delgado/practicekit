/// Which click the bar's button and ⌘K start and stop: the song's own, on
/// its found beats, while the song plays (a steady click would fight a band
/// that drifts); the metronome otherwise.
@MainActor
enum Click {
    case song(PlayerModel)
    /// The metronome, and the song open, if any: one with beats is paused,
    /// and its own click stops with the metronome, so one press of Stop
    /// leaves no click on; one without starts the metronome at its tempo.
    case metronome(MetronomeModel, song: PlayerModel?)

    /// The song's click when `player` has found beats, playing or paused,
    /// so the bar shows one tempo, the song's; the metronome when there is
    /// no such song, or while the song is paused with the metronome
    /// running, which the person started and the song takes over on play.
    init(metronome: MetronomeModel, player: PlayerModel?) {
        if let player, player.hasBeats, player.isPlaying || !metronome.isRunning {
            self = .song(player)
        } else {
            self = .metronome(metronome, song: player)
        }
    }

    /// The metronome, when the click is its: the song's click follows the
    /// song's tempo, which Slower, Faster and Tap don't change.
    var metronome: MetronomeModel? {
        if case .metronome(let metronome, _) = self { metronome } else { nil }
    }

    /// The song's click level when it is turned on.
    static let songLevel: Float = 0.8

    var isRunning: Bool {
        switch self {
        case .song(let player): player.clickVolume > 0
        case .metronome(let metronome, _): metronome.isRunning
        }
    }

    func toggle() {
        switch self {
        case .song(let player): player.clickVolume = isRunning ? 0 : Self.songLevel
        case .metronome(let metronome, let song):
            // Only a click that's on is turned off: each change is saved
            // beside the song.
            if metronome.isRunning, let song, song.hasBeats, song.clickVolume > 0 {
                song.clickVolume = 0
            }
            // A song whose beats weren't found, or aren't yet, still has a
            // tempo to click.
            if !metronome.isRunning, let song, song.beatSearch != .found,
                let bpm = song.song.info.fullSpeedBPM
            {
                metronome.settings.tempoBPM = song.metronomeTempo.tempo(
                    forSong: (Double(bpm) * song.speed).rounded(),
                    metronomeAt: metronome.settings.tempoBPM)
            }
            metronome.toggle()
        }
    }
}
