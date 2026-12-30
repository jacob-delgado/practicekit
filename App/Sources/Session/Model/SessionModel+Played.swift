import Coaching
import Practice
import PracticeVocabulary
import Theory

extension SessionModel {
    /// How the run being marked `rep` was played since the last run: over
    /// the stretch of the last pass played through, else the one played
    /// longest (``PlayedSinceLastRun``), at the slowest tempo of its last
    /// pass,
    /// with the guitar off only if it was off all that pass, and in the
    /// song's key only if Key didn't move it in that pass; with
    /// nothing played, as the song plays now. Nothing of the song in a
    /// step that doesn't play it.
    /// With the step's player closed (marked on another screen), as it
    /// played until it closed; to the click in place of the song's tracks,
    /// at the click's tempo. Every run, to the click too, ends what was
    /// played before it on a closed player
    /// (``StepPlaying/runMarked(livePlayed:)``).
    func takePlayed(forRun rep: Rep) -> HowPlayed {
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
        return player.song.id == focus.song && player.phase.isReady
    }
}

/// The player showing the step's song, as the session drives it: what
/// it played since the last run, its loop, the test set-up, and the
/// run's take.
@MainActor
protocol StepPlayer: AnyObject {
    /// How it plays the step's song now, as the coach reads it.
    var playing: HowPlayed { get }
    /// What was played since the last run was marked, forgotten as it is
    /// read; nil when nothing was.
    func takePlayed() -> PlayedSinceLastRun?
    /// Forgets what was played since the last run: what comes next starts
    /// the run afresh. A set-up forgets through
    /// ``SessionModel/forgetPlayed(on:)``, which forgets what players
    /// closed on the step played too.
    func forgetPlayed()
    /// Whether it counts the song in, as Play or Record does before the
    /// song comes in: none of the run can have been played yet, so no
    /// run is marked (``SessionRun/CountIn``).
    var isCountingIn: Bool { get }
    /// The song it shows.
    var songID: SongID { get }
    /// The song's parts the person confirmed: where a review's run
    /// through can have slipped.
    var songParts: [SongFocus.Part] { get }
    /// The song's sections, suggestions too, a part of the person's
    /// named as the steps call it ("Chorus 2"), a suggestion by its guess
    /// ("Chorus"): what a part steps back out through.
    var songSections: SongSections { get }
    /// Loops `part` from a bar before it to a bar after, or with none
    /// clears the loop.
    func loop(_ part: SongFocus.Part?)
    /// The loop over `part` that ``loop(_:)`` sets.
    func partLoop(over part: SongFocus.Part) -> PartLoop
    /// Sets the song up for a run that tests it, as far as its own
    /// settings go: full speed, all of it heard, and `part`, when given,
    /// looped.
    func setUpForTheTest(looping part: SongFocus.Part?)
    /// Holds the step's set-up for the run (``TestSetUp``), from the
    /// person's own Key and capo as the step's move `before` found them
    /// when it has one, telling `changed` what it holds after the person
    /// changes a control that ends part of it. Gives what it moved of Key
    /// and the capo; nil when nothing.
    func hold(
        _ setUp: TestSetUp, movedBefore before: KeyMove?,
        changed: @escaping (TestSetUp) -> Void
    ) -> KeyMove?
    /// Drops what it holds of the step's set-up: the person's own Key,
    /// capo and mix back, the guitar still off. Gives the song's key as
    /// read now, for Key's return to name; nil while it is unknown.
    func dropTheTestSetUp() -> ModalScale?
    /// The run was marked: a take recorded of it stops and is kept.
    func runMarked()
    /// The run's take can no longer be the run's, as another step begins
    /// or the song is set up otherwise: a take recorded of it stops and is
    /// kept, and one arming or armed is not made.
    func endTheRun()
}
