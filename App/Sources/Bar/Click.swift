/// Which click the bar's button and ⌘K start and stop: the song's own, on
/// its found beats, while the song plays (a steady click would fight a band
/// that drifts); the metronome otherwise.
@MainActor
enum Click {
    case song(PlayerModel)
    case metronome(MetronomeModel)

    /// The song's click when `player` is playing on found beats, else the
    /// metronome.
    init(metronome: MetronomeModel, player: PlayerModel?) {
        if let player, player.isPlaying, player.hasBeats {
            self = .song(player)
        } else {
            self = .metronome(metronome)
        }
    }

    /// The song's click level when it is turned on.
    static let songLevel: Float = 0.8

    var isRunning: Bool {
        switch self {
        case .song(let player): player.clickVolume > 0
        case .metronome(let metronome): metronome.isRunning
        }
    }

    func toggle() {
        switch self {
        case .song(let player): player.clickVolume = isRunning ? 0 : Self.songLevel
        case .metronome(let metronome): metronome.toggle()
        }
    }
}
