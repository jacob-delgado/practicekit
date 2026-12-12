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

    /// The song's own click turned on or off where the song shows it.
    func setSongsClick(on: Bool) {
        make(handOff.songClickSet(on: on))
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
        guard let metronome else {
            if on { player.songClick.turnOn() } else { player.songClick.turnOff() }
            return
        }
        Click(metronome: metronome, focused: player).setSongsClick(on: on)
    }
}
