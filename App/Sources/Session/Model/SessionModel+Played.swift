import Practice

extension SessionModel {
    /// How the run being marked `rep` was played since the last run: over
    /// the stretch played longest, at the slowest tempo of its last pass,
    /// with the guitar off only if it was off all that pass, and in the
    /// song's key only if Key didn't move it in that pass; with
    /// nothing played, as the song plays now. Nothing of the song in a
    /// step that doesn't play it.
    /// With the step's player closed (marked on another screen), as it
    /// played until it closed; to the click in place of the song's tracks,
    /// at the click's tempo. Every run, to the click too, ends what was
    /// played before it on a closed player
    /// (``StepPlaying/runMarked(livePlayed:)``).
    func played(forRun rep: Rep) -> HowPlayed {
        guard run.step.kind.playsSong else { return HowPlayed() }
        let live = stepPlayer?.takePlayed()
        let credit = changePlaying { $0.runMarked(livePlayed: live) }
        if let withClick = playedWithClick(atBPM: clickBPM) { return withClick }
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
    func playerShows(_ player: any StepPlayer, playing: HowPlayed) {
        let earlier = stepPlayer
        stepPlayer = player
        changePlaying { $0.playerShows(playing) }
        if player !== earlier { handedOver(from: earlier) }
    }

    /// No player shows the step's song: the window shows another screen,
    /// or another song.
    func noPlayerShows() {
        let earlier = stepPlayer
        stepPlayer = nil
        changePlaying { $0.noPlayerShows() }
        if earlier != nil { handedOver(from: earlier) }
    }

    /// The song was set up on `player` for what comes next (a tempo, a
    /// loop, the test): what it and every player closed on the step
    /// played before is none of the next run.
    func forgetPlayed(on player: some StepPlayer) {
        player.forgetPlayed()
        changePlaying { $0.playedForgotten() }
    }

    /// The click shows in place of the step's song's tracks, as `playing`.
    func clickShows(_ playing: HowPlayed) {
        changePlaying { $0.clickShows(playing) }
    }

    /// Keeps what the session screen's player shows as it closes, set up
    /// for the step: the person going to another screen can mark the run
    /// there.
    func sessionScreenPlayerClosing(_ player: PlayerModel) {
        guard showsTheStepsSong(player) else { return }
        let playing = HowPlayed(showing: player)
        let played = player.takePlayed()
        let runThrough = runThrough(over: player.songParts, playing: playing)
        changePlaying {
            $0.sessionScreenPlayerClosed(playing, played: played, runThrough: runThrough)
        }
    }

    /// Takes in what the song's own page shows as it closes, when it shows
    /// the step's song: its parts as named there, and what it played since
    /// the last run. Played nothing, it leaves how the step played as an
    /// earlier player showed it, as the page isn't set up for the step (no
    /// loop, the guitar heard); with none earlier, it is all there is.
    func songPagePlayerClosing(_ player: PlayerModel) {
        guard showsTheStepsSong(player) else { return }
        let played = player.takePlayed()
        changePlaying {
            $0.songPageClosed(HowPlayed(showing: player), played: played) {
                runThrough(over: player.songParts, playing: $0)
            }
        }
    }

    /// Whether `player` shows the step's song, loaded: one loading, or
    /// that couldn't open it, shows nothing of it yet, so what an earlier
    /// player showed stands, opening and closing alike.
    func showsTheStepsSong(_ player: PlayerModel) -> Bool {
        guard let focus = stepSong else { return false }
        return player.song.relativePath == focus.path && player.phase.isReady
    }
}

/// The player showing the step's song, as the session drives it: what
/// it played since the last run, its loop, the test set-up, and the
/// run's take.
@MainActor
protocol StepPlayer: AnyObject {
    /// What was played since the last run was marked, forgotten as it is
    /// read; nil when nothing was.
    func takePlayed() -> PlayedSinceLastRun?
    /// Forgets what was played since the last run: what comes next starts
    /// the run afresh. A set-up forgets through
    /// ``SessionModel/forgetPlayed(on:)``, which forgets what players
    /// closed on the step played too.
    func forgetPlayed()
    /// The song it shows, by its path in the library.
    var songPath: String { get }
    /// The song's parts the person confirmed: where a review's run
    /// through can have slipped.
    var songParts: [SongFocus.Part] { get }
    /// Loops `part` from a bar before it to a bar after, or with none
    /// clears the loop.
    func loop(_ part: SongFocus.Part?)
    /// Sets the song up for a run that tests it: full speed, in the band's
    /// key, its guitar off, and `part`, when given, looped.
    func setUpForTheTest(looping part: SongFocus.Part?)
    /// The run was marked: a take recorded of it stops and is kept.
    func runMarked()
    /// The run's take can no longer be the run's, as another step begins
    /// or the song is set up otherwise: a take recorded of it stops and is
    /// kept, and one arming or armed is not made.
    func endTheRun()
}
