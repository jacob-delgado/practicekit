import Practice
import Testing

/// How a run marked on any screen is credited, from the players that show
/// the step's song: the one showing it now, or the last to close.
struct StepPlayingTests {
    /// How a song plays, as the app reads it off a player: a name will do.
    typealias Playing = String

    private static let chorus = PlayedStretch.section(id: "chorus", name: "Chorus", loop: 60...80)
    private static let runThrough = RunThrough.Played(.song(parts: []), atFullSpeed: 92)

    /// `seconds` played over `stretch` from `start`, at `bpm`.
    private static func played(
        _ seconds: Double, over stretch: PlayedStretch = .wholeSong, from start: Double = 0,
        at bpm: Int = 80
    ) -> PlayedSinceLastRun {
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(
            from: start, to: start + seconds, over: stretch,
            sounding: PlayedSound(tempoBPM: bpm, guitarHeard: false))
        return played
    }

    /// The run through a player's parts give `playing`.
    private static func runThrough(_ playing: Playing) -> RunThrough.Played {
        RunThrough.Played(.song(parts: []), atFullSpeed: playing.count)
    }

    /// On step 1, the session's screen's player showed the step's song as
    /// `playing`, having played `played`, and closed; no player shows it.
    private static func closedOnStepOne(
        as playing: Playing = "looped", played: PlayedSinceLastRun? = played(30)
    ) -> StepPlaying<Playing> {
        var step = StepPlaying<Playing>(step: 1)
        step.playerShows(playing)
        step.sessionScreenPlayerClosed(playing, played: played, runThrough: runThrough)
        step.noPlayerShows()
        return step
    }

    @Test func aRunWithNothingShownIsCreditedWithNothingKnown() {
        // Arrange
        var step = StepPlaying<Playing>(step: 1)

        // Act
        let credit = step.runMarked(livePlayed: nil)

        // Assert
        #expect(credit.playing == nil)
        #expect(credit.played == nil)
    }

    @Test func aRunIsCreditedAsThePlayerShowingTheSongPlaysIt() {
        // Arrange
        var step = StepPlaying<Playing>(step: 1)
        step.playerShows("whole song")
        step.playerShows("looped")

        // Act
        let credit = step.runMarked(livePlayed: Self.played(30))

        // Assert
        #expect(credit.playing == "looped")
        #expect(credit.played == Self.played(30))
    }

    @Test func aRunMarkedOnAnotherScreenIsCreditedAsTheClosedPlayerShowedIt() {
        // Arrange
        var step = Self.closedOnStepOne()

        // Act
        let credit = step.runMarked(livePlayed: nil)

        // Assert
        #expect(credit.playing == "looped")
        #expect(credit.played == Self.played(30))
    }

    @Test func theRunAfterThatOneIsCreditedWithNothingPlayed() {
        // Arrange
        var step = Self.closedOnStepOne()
        _ = step.runMarked(livePlayed: nil)

        // Act
        let credit = step.runMarked(livePlayed: nil)

        // Assert: as it was set up, with nothing played since
        #expect(credit.playing == "looped")
        #expect(credit.played == nil)
    }

    @Test func theSongsPageHavingPlayedNothingLeavesTheStepsSetUp() {
        // Arrange
        var step = Self.closedOnStepOne()
        step.playerShows("whole song")

        // Act
        step.songPageClosed("whole song", played: nil, runThrough: Self.runThrough)
        step.noPlayerShows()

        // Assert: the step's loop and what it played, the run through
        // worked out over the page's parts
        #expect(step.playing == "looped")
        #expect(step.closedRunThrough == Self.runThrough("looped"))
        #expect(step.runMarked(livePlayed: nil).played == Self.played(30))
    }

    @Test func theSongsPageHavingPlayedIsTakenAsItShowed() {
        // Arrange
        var step = Self.closedOnStepOne()
        step.playerShows("whole song")

        // Act
        step.songPageClosed("whole song", played: Self.played(10), runThrough: Self.runThrough)
        step.noPlayerShows()

        // Assert
        #expect(step.playing == "whole song")
        #expect(step.closedRunThrough == Self.runThrough("whole song"))
    }

    @Test func theSongsPageWithNoPlayerBeforeItIsAllThereIs() {
        // Arrange
        var step = StepPlaying<Playing>(step: 1)
        step.playerShows("whole song")

        // Act
        step.songPageClosed("whole song", played: nil, runThrough: Self.runThrough)
        step.noPlayerShows()

        // Assert
        #expect(step.playing == "whole song")
        #expect(step.runMarked(livePlayed: nil).played == nil)
    }

    @Test func anotherStepForgetsWhatWasPlayedButNotHowItShowed() {
        // Arrange
        var step = Self.closedOnStepOne()

        // Act: on to step 2, a run there, then back to step 1
        step.stepChanged(to: 2)
        let onTheNext = step.runMarked(livePlayed: nil)
        step.stepChanged(to: 1)
        let onComingBack = step.runMarked(livePlayed: nil)

        // Assert
        #expect(onTheNext.playing == nil)
        #expect(onTheNext.played == nil)
        #expect(onComingBack.playing == "looped")
        #expect(onComingBack.played == nil)
    }

    @Test func aSetUpForgetsWhatPlayersClosedOnTheStepPlayed() {
        // Arrange: the bridge looped four minutes, then another screen and
        // back
        var step = Self.closedOnStepOne(played: Self.played(240, over: Self.chorus, from: 60))
        step.playerShows("whole song")

        // Act: Play the Whole Song set up, then once through
        step.playedForgotten()
        let credit = step.runMarked(livePlayed: Self.played(200))

        // Assert
        #expect(credit.played == Self.played(200))
    }

    @Test func theSongImportedAgainEndsTheClickShowingIt() {
        // Arrange: the step's song played with the click
        var step = StepPlaying<Playing>(step: 1)
        step.clickShows("to the click")

        // Act: its tracks back, with no player showing it yet
        step.clickEnded()

        // Assert
        #expect(step.playing == nil)
    }

    @Test func theSameStepAgainForgetsNothingPlayed() {
        // Arrange
        var step = Self.closedOnStepOne()

        // Act
        step.stepChanged(to: 1)

        // Assert
        #expect(step.runMarked(livePlayed: nil).played == Self.played(30))
    }

    @Test func aPlayerOfAnotherSongLeavingLeavesTheClick() {
        // Arrange: the step's song played with the click, its tracks gone,
        // while the song's page of another shows
        var step = StepPlaying<Playing>(step: 1)
        step.clickShows("to the click")

        // Act: that page left, or moved on to another song
        step.noPlayerShows()

        // Assert
        #expect(step.playing == "to the click")
    }

    @Test func theClickPlayingOneStepsSongShowsNoOtherSteps() {
        // Arrange: step 1's song played with the click, its tracks gone
        var step = StepPlaying<Playing>(step: 1)
        step.clickShows("to the click")

        // Act: on to step 2, with nothing telling of its song, and a run
        step.stepChanged(to: 2)
        let credit = step.runMarked(livePlayed: nil)

        // Assert: nothing known of how it played
        #expect(step.playing == nil)
        #expect(credit.playing == nil)
    }

    @Test func aRunMarkedForgetsWhatTheClosedPlayerPlayedEvenWithAnotherShowing() {
        // Arrange
        var step = Self.closedOnStepOne()
        step.playerShows("whole song")
        _ = step.runMarked(livePlayed: nil)

        // Act
        step.noPlayerShows()
        let credit = step.runMarked(livePlayed: nil)

        // Assert
        #expect(credit.playing == "looped")
        #expect(credit.played == nil)
    }

    @Test func aRunTakesInWhatAClosedPlayerPlayedBeforeTheOneShowing() throws {
        // Arrange: three minutes of the chorus at 60 on the session's
        // screen, then the song's own page
        let chorus = Self.played(180, over: Self.chorus, from: 60, at: 60)
        var step = Self.closedOnStepOne(played: chorus)
        step.playerShows("whole song")

        // Act: half a minute of the whole song at 92 there, and Clean
        let credit = step.runMarked(livePlayed: Self.played(30, at: 92))

        // Assert: the chorus, played longest, at its tempo
        let played = try #require(credit.played)
        #expect(credit.playing == "whole song")
        #expect(played.covered(by: .clean) == Self.chorus)
        #expect(played.sound?.slowestBPM == 60)
    }

    @Test func theSongsPageClosingTakesInWhatAnEarlierPlayerPlayed() {
        // Arrange
        var step = Self.closedOnStepOne(played: Self.played(180, over: Self.chorus, from: 60))
        step.playerShows("whole song")

        // Act: half a minute of the whole song on the page, then Clean on
        // another screen
        step.songPageClosed("whole song", played: Self.played(30), runThrough: Self.runThrough)
        step.noPlayerShows()
        let credit = step.runMarked(livePlayed: nil)

        // Assert
        #expect(credit.played?.covered(by: .clean) == Self.chorus)
    }

    @Test func theSessionScreensPlayerClosingTakesInWhatTheSongsPagePlayed() {
        // Arrange: three minutes of the chorus on the song's page, then
        // the session's screen
        var step = StepPlaying<Playing>(step: 1)
        step.playerShows("whole song")
        step.songPageClosed(
            "whole song", played: Self.played(180, over: Self.chorus, from: 60),
            runThrough: Self.runThrough)
        step.playerShows("looped")

        // Act: half a minute there, then Clean on another screen
        step.sessionScreenPlayerClosed(
            "looped", played: Self.played(30), runThrough: Self.runThrough)
        step.noPlayerShows()
        let credit = step.runMarked(livePlayed: nil)

        // Assert
        #expect(credit.played?.covered(by: .clean) == Self.chorus)
    }

    @Test func withNothingShowingTheCoachReadsTheSongAsTheClosedPlayerShowedIt() {
        // Arrange
        var step = StepPlaying<Playing>(step: 1)
        step.playerShows("looped")

        // Act
        step.sessionScreenPlayerClosed("looped", played: nil, runThrough: Self.runThrough)
        step.noPlayerShows()

        // Assert: as a run marked now is credited
        #expect(step.playing == "looped")
    }

    @Test func onAnotherStepTheCoachReadsNothingOfAPlayerClosedBefore() {
        // Arrange
        var step = Self.closedOnStepOne()

        // Act
        step.stepChanged(to: 2)

        // Assert
        #expect(step.playing == nil)
    }

    @Test func theCoachReadsThePlayerOrTheClickShowingTheSong() {
        // Arrange
        var step = StepPlaying<Playing>(step: 1)

        // Act
        step.playerShows("looped")
        let player = step.playing
        step.clickShows("to the click")

        // Assert
        #expect(player == "looped")
        #expect(step.playing == "to the click")
    }

    @Test func aRunToTheClickIsCreditedAsTheClickPlays() {
        // Arrange
        var step = StepPlaying<Playing>(step: 1)
        step.clickShows("to the click")

        // Act
        let credit = step.runMarked(livePlayed: nil)

        // Assert
        #expect(credit.playing == "to the click")
        #expect(credit.played == nil)
    }

    @Test func aRunToTheClickIsTheClicksOverAPlayerClosedBefore() {
        // Arrange: the chorus looped, then the song's tracks gone and the
        // click in their place
        var step = Self.closedOnStepOne(played: Self.played(300, over: Self.chorus, from: 60))
        step.clickShows("to the click")

        // Act
        let credit = step.runMarked(livePlayed: nil)

        // Assert: as the coach reads it
        #expect(credit.playing == "to the click")
        #expect(credit.played == nil)
        #expect(step.playing == "to the click")
    }

    @Test func runsToTheClickLeaveNothingPlayedBeforeForTheSongImportedAgain() {
        // Arrange: the chorus looped, then runs to the click
        var step = Self.closedOnStepOne(played: Self.played(300, over: Self.chorus, from: 60))
        step.clickShows("to the click")
        _ = step.runMarked(livePlayed: nil)

        // Act: the song imported again, half a minute of it, and a run
        step.playerShows("whole song")
        let credit = step.runMarked(livePlayed: Self.played(30))

        // Assert: not the chorus from before the click
        #expect(credit.played == Self.played(30))
    }

    @Test func theRunThroughIsTheClosedPlayersOnlyWhileNoPlayerShows() {
        // Arrange
        var step = Self.closedOnStepOne()

        // Act
        let closed = step.closedRunThrough
        step.playerShows("whole song")

        // Assert
        #expect(closed == Self.runThrough)
        #expect(step.closedRunThrough == nil)
    }
}
