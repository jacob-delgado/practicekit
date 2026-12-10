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
    /// played before it on a closed one.
    func played(forRun rep: Rep) -> HowPlayed {
        guard run.step.kind.playsSong else { return HowPlayed() }
        if let withClick = playedWithClick(atBPM: clickBPM) { return withClick }
        let shown = shownOnThisStep
        stepShown?.since = nil
        if runsPlayed == nil, let shown {
            return Self.played(rep, as: shown.playing, since: shown.since)
        }
        return Self.played(rep, as: songPlaying, since: runsPlayed?.takePlayed())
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

    /// What the player showed as it closed, if it showed the step on now.
    var shownOnThisStep: StepShown? {
        guard let stepShown, stepShown.step == run.index else { return nil }
        return stepShown
    }

    /// Keeps what the session screen's player shows as it closes, set up
    /// for the step: the person going to another screen can mark the run
    /// there.
    func stepPlayerClosing(_ player: PlayerModel) {
        guard showsTheStepsSong(player) else { return }
        keep(player, playing: HowPlayed(showing: player), since: player.takePlayed())
    }

    /// Takes in what the song's own page shows as it closes, when it shows
    /// the step's song: its parts as named there, and what it played since
    /// the last run. Played nothing, it leaves how the step played as an
    /// earlier player showed it, as the page isn't set up for the step (no
    /// loop, the guitar heard); with none earlier, it is all there is.
    func songPagePlayerClosing(_ player: PlayerModel) {
        guard showsTheStepsSong(player) else { return }
        if let since = player.takePlayed() {
            keep(player, playing: HowPlayed(showing: player), since: since)
        } else {
            let earlier = shownOnThisStep
            keep(
                player, playing: earlier?.playing ?? HowPlayed(showing: player),
                since: earlier?.since)
        }
    }

    /// Whether `player` shows the step's song, loaded: one closed before
    /// then showed nothing of it, so what an earlier player showed stands.
    private func showsTheStepsSong(_ player: PlayerModel) -> Bool {
        guard let focus = stepSong else { return false }
        return player.song.relativePath == focus.path && player.phase == .ready
    }

    /// Keeps what `player` showed of the step on now, played as `playing`
    /// with `since` played since the last run.
    private func keep(_ player: PlayerModel, playing: HowPlayed, since: PlayedSinceLastRun?) {
        stepShown = StepShown(
            step: run.index, playing: playing, since: since,
            runThrough: runThrough(over: player.songParts, playing: playing))
    }
}

/// What the step's player showed as it closed: how its song played, what
/// was played since the last run, and what the review's run through
/// plays.
struct StepShown {
    let step: Int
    let playing: HowPlayed
    var since: PlayedSinceLastRun?
    let runThrough: RunThrough.Played
}
