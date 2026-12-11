import Metronome

/// The click the bar's button and ⌘K start and stop: the hand-off
/// (``ClickHandOff``) as `metronome` and the song in `player` stand now,
/// and its changes carried out on them.
@MainActor
struct Click {
    let metronome: MetronomeModel
    /// The song open, whose beats its own click follows.
    let player: PlayerModel?
    /// The tempo of the session's step, if it has one: a click started
    /// beside a paused song starts at it, as the bar promises.
    var stepTempoBPM: Int?

    /// Who clicks, as things stand.
    var handOff: ClickHandOff {
        ClickHandOff(song: song, metronomeIsRunning: metronome.isRunning)
    }

    /// The song open, as the hand-off sees it.
    private var song: ClickHandOff.Song? {
        player.map {
            ClickHandOff.Song(
                beatsFound: $0.hasBeats, isPlaying: $0.isPlaying, clickIsOn: $0.songClick.isOn)
        }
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
        make(handOff.pressed(inAStepAt: stepTempoBPM))
    }

    /// The Metronome window's Start or Stop: the song's own click while
    /// it plays on its beats, never a second beside it; else the
    /// metronome.
    func metronomeWindowPressed() {
        make(handOff.metronomeWindowPressed())
    }

    /// A session step with a tempo, or a sound giving back the click it
    /// borrowed, asks for the click: the song's own while it plays on its
    /// beats, never the metronome beside it. Returns what it changed.
    @discardableResult
    func askForTheClick() -> [ClickHandOff.Change] {
        let changes = handOff.clickAskedFor()
        make(changes)
        return changes
    }

    /// The song started playing on its beats: its click takes over.
    func songStartedPlaying() {
        make(handOff.songStartedPlaying())
    }

    private func make(_ changes: [ClickHandOff.Change]) {
        for change in changes {
            switch change {
            case .startMetronome: start(at: nil)
            case .startMetronomeAtTheSongsTempo: start(at: songsTempo())
            case .startMetronomeAtTheStepsTempo(let bpm): start(at: Double(bpm))
            case .stopMetronome: if metronome.isRunning { metronome.toggle() }
            case .turnSongClickOn: player?.songClick.turnOn()
            case .turnSongClickOff: player?.songClick.turnOff()
            }
        }
    }

    /// Starts the metronome, unless it clicks already, at `tempo` if there
    /// is one, else its own. Worked out only to start, as the song's
    /// tempo, once taken, is kept (``TempoFromSong``).
    private func start(at tempo: @autoclosure () -> Double?) {
        guard !metronome.isRunning else { return }
        if let tempo = tempo() { metronome.settings.tempoBPM = tempo }
        metronome.toggle()
    }

    /// The tempo the song's click plays on its beats; a song whose beats
    /// weren't found, or aren't yet, still has a tempo to click: its own
    /// at the speed it plays, until the metronome's is set otherwise
    /// (``TempoFromSong``). Nil when the song has no tempo.
    private func songsTempo() -> Double? {
        guard let player else { return nil }
        if player.hasBeats { return player.clickTempoBPM.map(Double.init) }
        guard let bpm = player.song.info.fullSpeedBPM else { return nil }
        return player.metronomeTempo.tempo(
            forSong: (Double(bpm) * player.speed).rounded(),
            metronomeAt: metronome.settings.tempoBPM)
    }
}
