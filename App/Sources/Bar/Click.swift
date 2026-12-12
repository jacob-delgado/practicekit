import Metronome

/// The click the bar's button, ⌘K and the Metronome window start and
/// stop: the hand-off (``ClickHandOff``) as `metronome`, its step's tempo
/// and the song in `player` stand now, and its changes carried out on
/// them, the song's own click and the metronome together or neither.
@MainActor
struct Click {
    let metronome: MetronomeModel
    /// The song open, whose beats its own click follows.
    let player: PlayerModel?

    /// The click beside `focused`, the song in the window in front, or
    /// else the song the metronome has beside it, whichever window that
    /// is in: ⌘K, the bar and the Metronome window answer alike.
    init(metronome: MetronomeModel, focused: PlayerModel? = nil) {
        self.metronome = metronome
        player = focused ?? metronome.songBeside
    }

    /// Who clicks, as things stand.
    var handOff: ClickHandOff {
        ClickHandOff(
            song: song, metronomeIsRunning: metronome.isRunning,
            stepTempoBPM: metronome.stepTempoBPM)
    }

    /// The song open, as the hand-off sees it.
    private var song: ClickHandOff.Song? {
        player.map {
            ClickHandOff.Song(
                beatsFound: $0.hasBeats, isPlaying: $0.isPlaying, click: $0.clickForHandOff)
        }
    }

    /// The metronome, when the bar shows its click: the song's click
    /// follows the song's tempo, which Slower, Faster and Tap don't change.
    var shownMetronome: MetronomeModel? {
        handOff.showsTheSongsClick ? nil : metronome
    }

    /// Whether the bar's button says Stop: a click is heard.
    var isRunning: Bool { handOff.isClicking }

    /// The click heard, whose tempo a rep away from the song is kept with
    /// (``TempoHeard``): the song's, at its speed, as it plays on its beats
    /// in a step, its click on or off; else the metronome's while it
    /// clicks; nil with neither.
    var heard: TempoHeard.Click? {
        if handOff.holdsTheMetronome { return player?.clickTempoBPM.map { .songPlaying(bpm: $0) } }
        return metronome.isRunning
            ? .metronome(bpm: Int(metronome.settings.tempoBPM.rounded())) : nil
    }

    /// The bar's button, ⌘K, or the Metronome window's Start or Stop.
    func toggle() {
        make(handOff.pressed())
    }

    /// A sound giving back the click it borrowed asks for it: the song's
    /// own while a song with found beats is open, never the metronome
    /// beside it.
    func askForTheClick() {
        make(handOff.clickAskedFor())
    }

    /// A session step with a tempo of its own began: returns which click
    /// it started.
    func stepBegan() -> ClickHandOff.StepClick {
        let start = handOff.stepBegan()
        make(start.changes)
        return start.started
    }

    /// The step that started `started` ended.
    func stepEnded(started: ClickHandOff.StepClick) {
        make(handOff.stepEnded(started: started))
    }

    /// The song's own click turned on or off where the song shows it.
    func setSongsClick(on: Bool) {
        make(handOff.songClickSet(on: on))
    }

    /// The song started playing on its beats, or they were found as it
    /// plays: its click takes over from a metronome running beside it, in
    /// the same call (``MetronomeModel/open(_:)``).
    func songStartedPlaying() {
        make(handOff.songStartedPlaying())
    }

    private func make(_ changes: [ClickHandOff.Change]) {
        // A song's own click turned on is heard over another's on in
        // another window, which is held silent meanwhile.
        defer { metronome.holdTheClicks() }
        for change in changes {
            switch change {
            case .startMetronome: start(at: nil)
            case .startMetronomeAtTheSongsTempo: start(at: songsTempo())
            case .startMetronomeAtTheStepsTempo(let bpm): start(at: Double(bpm))
            case .stopMetronome: if metronome.isRunning { metronome.toggle() }
            case .turnSongClickOn: player?.songClick.turnOn()
            case .turnSongClickOff: player?.songClick.turnOff()
            case .playSongClickWhilePaused: player?.playClickWhilePaused()
            case .stopSongClickWhilePaused: player?.stopClickWhilePaused()
            }
        }
    }

    /// Starts the metronome, unless it clicks already, at `tempo` if there
    /// is one, else its own. Worked out only to start, as the song's
    /// tempo, once taken, is kept (``TempoFromSong``).
    private func start(at tempo: @autoclosure () -> Double?) {
        guard !metronome.isRunning else { return }
        if let tempo = tempo() { metronome.settings.tempoBPM = tempo }
        metronome.start(beside: player)
    }

    /// The tempo a song without found beats has to click at: its own at
    /// the speed it plays, until the metronome's is set otherwise
    /// (``TempoFromSong``). Nil when the song has no tempo.
    private func songsTempo() -> Double? {
        guard let player, let bpm = player.song.info.fullSpeedBPM else { return nil }
        return player.metronomeTempo.tempo(
            forSong: (Double(bpm) * player.speed).rounded(),
            metronomeAt: metronome.settings.tempoBPM)
    }
}

extension Click {
    /// Turns `player`'s own click on or off where the song shows it,
    /// through the hand-off with `metronome` when there is one.
    static func setSongsClick(on: Bool, of player: PlayerModel, beside metronome: MetronomeModel?) {
        guard let metronome else {
            if on { player.songClick.turnOn() } else { player.songClick.turnOff() }
            return
        }
        Click(metronome: metronome, focused: player).setSongsClick(on: on)
    }
}
