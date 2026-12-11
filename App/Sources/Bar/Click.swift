/// Which click the bar's button and ⌘K start and stop: the song's own, on
/// its found beats, while the song plays (a steady click would fight a band
/// that drifts); the metronome otherwise.
@MainActor
enum Click {
    case song(PlayerModel)
    /// The metronome, and a paused song with beats whose own click stops
    /// with it, so one press of Stop leaves no click on.
    case metronome(MetronomeModel, pausedSong: PlayerModel?)

    /// The song's click when `player` has found beats, playing or paused,
    /// so the bar shows one tempo, the song's; the metronome when there is
    /// no such song, or while the song is paused with the metronome
    /// running, which the person started and the song takes over on play.
    init(metronome: MetronomeModel, player: PlayerModel?) {
        if let player, player.hasBeats, player.isPlaying || !metronome.isRunning {
            self = .song(player)
        } else {
            self = .metronome(metronome, pausedSong: player?.hasBeats == true ? player : nil)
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
        case .metronome(let metronome, let pausedSong):
            // Only a click that's on is turned off: each change is saved
            // beside the song.
            if metronome.isRunning, let pausedSong, pausedSong.clickVolume > 0 {
                pausedSong.clickVolume = 0
            }
            metronome.toggle()
        }
    }
}
