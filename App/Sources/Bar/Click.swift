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

    /// Why the click asked for can't be heard: the metronome's, as the
    /// bar shows it, couldn't reach the speakers. Nil when it can be, or
    /// when it's the song's own click, which the song's player plays.
    var whyUnheard: String? { shownMetronome?.problem }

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

    /// ⌘K, the bar's No Click Sound, or the Metronome window's Try Again
    /// (Space there), while the click can't reach the speakers: tries
    /// again, and a click that can now starts, as asked; one that still
    /// can't is shown why, by `showWhy` opening the Metronome window, where
    /// VoiceOver hears the reason (``MetronomeProblem``). In the window,
    /// it shows already.
    func startTryingAgain(orShowWhy showWhy: () -> Void = {}) {
        metronome.tryAgain()
        guard whyUnheard != nil else { return toggle() }
        metronome.askWhy()
        showWhy()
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
    /// through the hand-off with `metronome`.
    static func setSongsClick(on: Bool, of player: PlayerModel, beside metronome: MetronomeModel) {
        metronome.make(metronome.handOff(beside: player).songClickSet(on: on), beside: player)
    }

    /// Song Tempo opening over `player`: its own click goes on, so the
    /// tempo chosen is heard against the song, taking over from the
    /// metronome; says what to put back as it closes.
    static func tryOutSongsClick(
        of player: PlayerModel, beside metronome: MetronomeModel
    ) -> SongClickTryout {
        let tryout = SongClickTryout(
            metronome.handOff(beside: player), clickIsOn: player.songClick.isOn,
            personSwitches: metronome.personSwitches)
        metronome.make(tryout.changes, beside: player)
        return tryout
    }

    /// Song Tempo closing over `player`: what `tryout` changed goes back,
    /// unless the person changed it meanwhile.
    static func endTryout(
        _ tryout: SongClickTryout, of player: PlayerModel, beside metronome: MetronomeModel
    ) {
        let changes = tryout.ended(
            metronome.handOff(beside: player), clickIsOn: player.songClick.isOn,
            personSwitches: metronome.personSwitches)
        metronome.make(changes, beside: player)
    }
}

extension Click {
    /// The song's own click as the bar and the Metronome window title it,
    /// short: "Click: about 92 BPM", "Click off: about 92 BPM", or "Click
    /// at Play: about 92 BPM" while it waits for Play.
    func songsClickTitle(_ song: PlayerModel) -> String {
        let said =
            switch handOff {
            case .songPaused(.off), .songPlaying(clickIsOn: false),
                .songPlayingInAStep(_, clickIsOn: false, _):
                "Click off: "
            case .songPaused(.on): "Click at Play: "
            default: "Click: "
            }
        return said + song.aboutClickTempo
    }

    /// What the title leaves out, beside it where there's room, in its
    /// help and to VoiceOver: "Following the band", what to know of its
    /// tempo ("; tempo estimated"), and, as the song plays in a step, the
    /// step's click to come at pause.
    func songsClickNote(_ song: PlayerModel) -> String {
        let following =
            "Following the band" + (song.clickTempoCaveat.map { "; " + $0.lowercased() } ?? "")
        guard let stepTempo = handOff.stepTempoBesideTheSong else { return following }
        return following + ". Step's click at pause: \(stepTempo) BPM"
    }
}
