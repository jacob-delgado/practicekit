import Practice

extension SessionModel {
    /// How the run being marked `rep` was played since the last run: over
    /// the stretch played longest, at the slowest tempo of its last pass,
    /// with the guitar off only if it was off all that pass, and in the
    /// song's key only if Key didn't move it in that pass; with
    /// nothing played, as the song plays now. Nothing of the song in a
    /// step that doesn't play it.
    /// With the step's player closed (marked on another screen), as it
    /// played until it closed.
    func played(forRun rep: Rep) -> HowPlayed {
        guard run.step.kind.playsSong else { return HowPlayed() }
        if let withClick = playedWithClick(atBPM: clickBPM) { return withClick }
        if runsPlayed == nil, let shown = shownOnThisStep {
            stepShown?.since = nil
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

    /// Keeps what `player` shows as it closes, when it shows the step's
    /// song: the person going to another screen can mark the run there.
    func playerClosing(_ player: PlayerModel) {
        guard let focus = stepSong, player.song.relativePath == focus.path else { return }
        let playing = HowPlayed(showing: player)
        stepShown = StepShown(
            step: run.index, playing: playing, since: player.takePlayed(),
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
