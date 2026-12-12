import Practice

extension SessionModel {
    /// How the run being marked `rep` was played since the last run: over
    /// the stretch played longest, at the slowest tempo of its last pass,
    /// with the guitar off only if it was off all that pass, and in the
    /// song's key only if Key didn't move it in that pass; with
    /// nothing played, as the song plays now. Nothing of the song in a
    /// step that doesn't play it.
    /// With the step's player closed (marked on another screen), as it
    /// played until it closed. A run marked on any player ends what was
    /// played before it on a closed one (``StepPlaying/runMarked(livePlayed:)``).
    func played(forRun rep: Rep) -> HowPlayed {
        guard run.step.kind.playsSong else { return HowPlayed() }
        if let withClick = playedWithClick(atBPM: clickBPM) { return withClick }
        let credit = stepPlaying.runMarked(livePlayed: stepPlayer?.takePlayed())
        return Self.played(rep, as: credit.playing ?? HowPlayed(), since: credit.played)
    }

    private static func played(
        _ rep: Rep, as playing: HowPlayed, since: PlayedSinceLastRun?
    ) -> HowPlayed {
        var played = playing
        guard let since else { return played }
        if let covered = since.covered(by: rep) { played.covering = covered }
        if let sound = since.sound {
            if let slowest = sound.slowestBPM { played.tempoBPM = slowest }
            played.guitar = sound.heardTheGuitar ? .heard : .silent
            played.keyShift = sound.keyShift
        }
        return played
    }

    /// `player` shows the step's song, as `playing`: newly handed over, or
    /// playing it otherwise. The window says so on every screen. A player
    /// newly handed over forgets what it played before: looping the
    /// chorus before the session, or in a step with no song, is none of
    /// this step's runs.
    func playerShows(_ player: any RunsPlayed, playing: HowPlayed) {
        let before = songPlaying
        let earlier = stepPlayer
        stepPlaying.playerShows(playing)
        stepPlayer = player
        followPlaying(from: before)
        if player !== earlier { handedOver(from: earlier) }
    }

    /// No player shows the step's song: the window shows another screen,
    /// or another song.
    func noPlayerShows() {
        let before = songPlaying
        let earlier = stepPlayer
        stepPlaying.noPlayerShows()
        stepPlayer = nil
        followPlaying(from: before)
        if earlier != nil { handedOver(from: earlier) }
    }

    /// The click shows in place of the step's song's tracks, as `playing`.
    func clickShows(_ playing: HowPlayed) {
        let before = songPlaying
        stepPlaying.clickShows(playing)
        followPlaying(from: before)
    }

    /// Keeps what the session screen's player shows as it closes, set up
    /// for the step: the person going to another screen can mark the run
    /// there.
    func stepPlayerClosing(_ player: PlayerModel) {
        guard showsTheStepsSong(player) else { return }
        let playing = HowPlayed(showing: player)
        stepPlaying.stepsPlayerClosed(
            playing, played: player.takePlayed(),
            runThrough: runThrough(over: player.songParts, playing: playing))
    }

    /// Takes in what the song's own page shows as it closes, when it shows
    /// the step's song: its parts as named there, and what it played since
    /// the last run. Played nothing, it leaves how the step played as an
    /// earlier player showed it, as the page isn't set up for the step (no
    /// loop, the guitar heard); with none earlier, it is all there is.
    func songPagePlayerClosing(_ player: PlayerModel) {
        guard showsTheStepsSong(player) else { return }
        stepPlaying.songPageClosed(HowPlayed(showing: player), played: player.takePlayed()) {
            runThrough(over: player.songParts, playing: $0)
        }
    }

    /// Whether `player` shows the step's song, loaded: one closed before
    /// then showed nothing of it, so what an earlier player showed stands.
    private func showsTheStepsSong(_ player: PlayerModel) -> Bool {
        guard let focus = stepSong else { return false }
        return player.song.relativePath == focus.path && player.phase.isReady
    }
}
