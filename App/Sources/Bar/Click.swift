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
    /// is in: ⌘K, the bar and the Metronome window answer alike. While
    /// that song's own click is held for another song's, heard in its own
    /// window, it is that one's, the click heard
    /// (``ClickOwners/songHeard(over:)``).
    init(metronome: MetronomeModel, focused: PlayerModel? = nil) {
        self.metronome = metronome
        player = metronome.songHeard(over: focused ?? metronome.songBeside)
    }

    /// Who clicks, as things stand.
    var handOff: ClickHandOff { metronome.handOff(beside: player) }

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

    /// Carries out `changes` on the metronome and the song open, then
    /// holds the clicks as they stand after them: a song's own click
    /// turned on is heard over another's on in another window, which is
    /// held silent meanwhile.
    private func make(_ changes: [ClickHandOff.Change]) {
        metronome.make(changes, beside: player)
    }
}

extension Click {
    /// Turns `player`'s own click on or off where the song shows it,
    /// through the hand-off with `metronome` when there is one.
    static func setSongsClick(on: Bool, of player: PlayerModel, beside metronome: MetronomeModel?) {
        carryOut(
            handOff(of: player, beside: metronome).songClickSet(on: on), on: player,
            beside: metronome)
    }

    /// Song Tempo opening over `player`: its own click goes on, so the
    /// tempo chosen is heard against the song, taking over from the
    /// metronome; says what to put back as it closes.
    static func tryOutSongsClick(
        of player: PlayerModel, beside metronome: MetronomeModel?
    ) -> SongClickTryout {
        let tryout = SongClickTryout(
            handOff(of: player, beside: metronome), clickIsOn: player.songClick.isOn)
        carryOut(tryout.changes, on: player, beside: metronome)
        return tryout
    }

    /// Song Tempo closing over `player`: what `tryout` changed goes back,
    /// unless the person changed it meanwhile.
    static func endTryout(
        _ tryout: SongClickTryout, of player: PlayerModel, beside metronome: MetronomeModel?
    ) {
        let changes = tryout.ended(
            handOff(of: player, beside: metronome), clickIsOn: player.songClick.isOn)
        carryOut(changes, on: player, beside: metronome)
    }

    /// The hand-off beside `player`: with no metronome, as one stopped.
    private static func handOff(
        of player: PlayerModel, beside metronome: MetronomeModel?
    ) -> ClickHandOff {
        metronome?.handOff(beside: player)
            ?? ClickHandOff(song: player.handOffSong, metronomeIsRunning: false)
    }

    /// Carries out `changes` beside `player`; with no metronome, a preview
    /// has only the song's own click to change.
    private static func carryOut(
        _ changes: [ClickHandOff.Change], on player: PlayerModel, beside metronome: MetronomeModel?
    ) {
        if let metronome { return metronome.make(changes, beside: player) }
        for change in changes {
            switch change {
            case .turnSongClickOn: player.songClick.carryOut(.turnOn)
            case .turnSongClickOff: player.songClick.carryOut(.turnOff)
            case .playSongClickWhilePaused: player.songClick.carryOut(.playOn)
            case .stopSongClickWhilePaused: player.songClick.carryOut(.stopPlayingOn)
            case .startMetronome, .startMetronomeAtTheSongsTempo, .startMetronomeAtTheStepsTempo,
                .stopMetronome:
                break
            }
        }
    }
}
