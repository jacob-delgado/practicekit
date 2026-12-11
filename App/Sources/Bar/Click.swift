import Metronome

/// The click the bar's button and ⌘K start and stop: the hand-off
/// (``ClickHandOff``) as `metronome` and the song in `player` stand now,
/// and its changes carried out on them.
@MainActor
struct Click {
    let metronome: MetronomeModel
    /// The song open, whose beats its own click follows.
    let player: PlayerModel?

    /// The song's click level when it is turned on.
    static let songLevel: Float = 0.8

    /// Who clicks, as things stand.
    var handOff: ClickHandOff {
        ClickHandOff(song: songWithBeats, metronomeIsRunning: metronome.isRunning)
    }

    /// The song open, as the hand-off sees it, if its beats were found.
    private var songWithBeats: ClickHandOff.Song? {
        guard let player, player.hasBeats else { return nil }
        return ClickHandOff.Song(isPlaying: player.isPlaying, clickIsOn: player.clickVolume > 0)
    }

    /// The metronome, when the bar shows its click: the song's click
    /// follows the song's tempo, which Slower, Faster and Tap don't change.
    var shownMetronome: MetronomeModel? {
        handOff.showsTheSongsClick ? nil : metronome
    }

    /// Whether the bar's button says Stop.
    var isRunning: Bool { handOff.isClicking }

    /// The bar's button, or ⌘K.
    func toggle() {
        make(handOff.pressed())
    }

    /// The song started playing on its beats: its click takes over.
    func songStartedPlaying() {
        make(handOff.songStartedPlaying())
    }

    private func make(_ changes: [ClickHandOff.Change]) {
        for change in changes {
            switch change {
            case .startMetronome:
                guard !metronome.isRunning else { break }
                takeTheTempoOfASongWithoutBeats()
                metronome.toggle()
            case .startMetronomeAtTheSongsTempo:
                if let bpm = player?.clickTempoBPM { metronome.settings.tempoBPM = Double(bpm) }
                if !metronome.isRunning { metronome.toggle() }
            case .stopMetronome: if metronome.isRunning { metronome.toggle() }
            case .turnSongClickOn: player?.clickVolume = Self.songLevel
            case .turnSongClickOff: player?.clickVolume = 0
            }
        }
    }

    /// A song whose beats weren't found, or aren't yet, still has a tempo
    /// to click: the metronome starts at it, until its tempo is set
    /// otherwise (``TempoFromSong``).
    private func takeTheTempoOfASongWithoutBeats() {
        guard let player, player.beatSearch != .found,
            let bpm = player.song.info.fullSpeedBPM
        else { return }
        metronome.settings.tempoBPM = player.metronomeTempo.tempo(
            forSong: (Double(bpm) * player.speed).rounded(),
            metronomeAt: metronome.settings.tempoBPM)
    }
}
