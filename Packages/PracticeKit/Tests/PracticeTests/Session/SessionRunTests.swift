import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

struct SessionRunTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)

    private static let song = SongFocus.whole(songA)

    /// Warm-up 2 min, song 5 min, eyes closed 1 min.
    private static func run(at date: Date = start) throws -> SessionRun {
        SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.drill(.warmUp), minutes: 2), PlannedStep(.song(song), minutes: 5),
                PlannedStep(.eyesClosed(song), minutes: 1),
            ]).approve(),
            at: date)
    }

    // MARK: Time

    @Test func elapsedTimeLeavesOutPauses() throws {
        // Arrange
        var run = try Self.run()

        // Act: 60 s playing, 30 s paused, 90 s playing
        try run.pause(at: Self.start + 60)
        try run.resume(at: Self.start + 90)

        // Assert
        #expect(run.elapsed(at: Self.start + 180) == 150)
        #expect(run.paused(at: Self.start + 180) == 30)
    }

    @Test func timeGoesToTheStepItWasSpentInWhateverTheClockLastSaw() throws {
        // Arrange: nothing ticked while the person was on another screen
        var run = try Self.run()

        // Act: on to the song five minutes in
        try run.go(to: 1, at: Self.start + 300)

        // Assert: the warm-up gets its five minutes, the song none yet
        #expect(run.seconds(inStep: 0, at: Self.start + 300) == 300)
        #expect(run.seconds(inStep: 1, at: Self.start + 300) == 0)
        #expect(run.seconds(inStep: 1, at: Self.start + 330) == 30)
    }

    @Test func timeAsleepIsntPractice() throws {
        // Arrange
        var run = try Self.run()

        // Act: the Mac sleeps 10 minutes in, for an hour
        try run.pause(.macSlept, at: Self.start + 600)
        let asleep = run.pause
        try run.resume(at: Self.start + 4_200)

        // Assert
        #expect(asleep == .macSlept)
        #expect(run.elapsed(at: Self.start + 4_260) == 660)
    }

    @Test func aStepChimesOnceWhenItsTimeIsUp() throws {
        // Arrange
        var run = try Self.run()

        // Act & Assert: the warm-up's two minutes
        #expect(run.tick(at: Self.start + 100) == nil)
        #expect(run.tick(at: Self.start + 120) == 0)
        #expect(run.tick(at: Self.start + 130) == nil)
        #expect(run.remaining(at: Self.start + 130) == -10)
    }

    @Test func aPausedStepNeitherCountsDownNorChimes() throws {
        // Arrange
        var run = try Self.run()
        try run.pause(at: Self.start + 60)

        // Act & Assert
        #expect(run.tick(at: Self.start + 600) == nil)
        #expect(run.remaining(at: Self.start + 600) == 60)
    }

    // MARK: What each state refuses

    @Test func aPausedSessionCountsNoRep() throws {
        // Arrange: on the song, paused
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 10)
        try run.pause(at: Self.start + 20)

        // Act & Assert
        #expect(!run.canRecordRep)
        #expect(throws: SessionRun.Failure.notRunning) {
            try run.record(.clean, countIn: .notUnderWay)
        }
    }

    @Test func anEndedSessionRefusesStepsRepsAndHelp() throws {
        // Arrange: finished on the last step
        var run = try Self.run()
        try run.go(to: 2, at: Self.start + 60)
        try run.finish(at: Self.start + 120)

        // Act & Assert
        #expect(!run.canGoBack && !run.canGoForward)
        #expect(throws: SessionRun.Failure.ended) { try run.go(to: 0, at: Self.start + 130) }
        #expect(throws: SessionRun.Failure.ended) { try run.record(.clean, countIn: .notUnderWay) }
        #expect(throws: SessionRun.Failure.ended) { try run.askForHelp(.stuck) }
        #expect(throws: SessionRun.Failure.ended) { try run.interrupt(at: Self.start + 140) }
        #expect(run.elapsed(at: Self.start + 900) == 120)
    }

    @Test func aSessionFinishesOnlyOnItsLastStep() throws {
        // Arrange
        var run = try Self.run()

        // Act & Assert
        #expect(throws: SessionRun.Failure.notLastStep) { try run.finish(at: Self.start + 60) }
    }

    @Test(arguments: [PracticeStep.tune, .hearIt(.whole(songA)), .rest])
    func aStepWithoutRepsCountsNone(step: PracticeStep) throws {
        // Arrange: a session of that step alone
        var run = SessionRun(
            plan: try PlanDraft(suggested: [PlannedStep(step, minutes: 5)]).approve(),
            at: Self.start)

        // Act & Assert
        #expect(throws: SessionRun.Failure.noReps) { try run.record(.clean, countIn: .notUnderWay) }
    }

    // MARK: Stopping

    @Test func stoppingCanBeCancelledAndPracticeGoesOnAsItWas() throws {
        // Arrange
        var run = try Self.run()

        // Act: Stop asked at 1 minute, answered "keep practicing" at 1:20
        try run.askToStop(at: Self.start + 60)
        try run.cancelStop(at: Self.start + 80)

        // Assert: running again, the 20 s of asking not counted
        #expect(run.isRunning)
        #expect(run.elapsed(at: Self.start + 120) == 100)
        #expect(run.seconds(inStep: 0, at: Self.start + 120) == 100)
    }

    @Test func aPausedSessionStaysPausedWhenStopIsCancelled() throws {
        // Arrange
        var run = try Self.run()
        try run.pause(at: Self.start + 30)

        // Act
        try run.askToStop(at: Self.start + 60)
        try run.cancelStop(at: Self.start + 90)

        // Assert
        #expect(run.pause == .byPerson)
    }

    @Test func stoppingEndsAtTheMomentStopWasAsked() throws {
        // Arrange: in the song, a minute in
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 120)
        try run.askToStop(at: Self.start + 180)

        // Act: answered a while later
        try run.stop()

        // Assert: the song, cut short, isn't paced; the warm-up is
        #expect(run.state == .ended(.stopped, at: Self.start + 180))
        #expect(run.elapsed(at: Self.start + 999) == 180)
        #expect(run.pacedSeconds == [120, nil, nil])
    }

    @Test func stopCanOnlyBeAnsweredOnceAsked() throws {
        // Arrange
        var run = try Self.run()

        // Act & Assert
        #expect(throws: SessionRun.Failure.notAskingToStop) { try run.stop() }
        #expect(throws: SessionRun.Failure.notAskingToStop) {
            try run.cancelStop(at: Self.start)
        }
    }

    @Test func anInterruptionWhileAskingEndsAtTheAsking() throws {
        // Arrange
        var run = try Self.run()
        try run.askToStop(at: Self.start + 90)

        // Act: the app quits before the answer
        try run.interrupt(at: Self.start + 500)

        // Assert
        #expect(run.state == .ended(.interrupted, at: Self.start + 90))
    }

    @Test func aFinishedSessionPacesEveryStepEntered() throws {
        // Arrange: warm-up, then straight to eyes closed
        var run = try Self.run()
        try run.go(to: 2, at: Self.start + 100)

        // Act
        try run.finish(at: Self.start + 160)

        // Assert: the song was never entered
        #expect(run.pacedSeconds == [100, nil, 60])
    }

    @Test func endingWhilePausedEndsPracticeWhereThePauseBegan() throws {
        // Arrange
        var run = try Self.run()
        try run.pause(at: Self.start + 50)

        // Act
        try run.interrupt(at: Self.start + 400)

        // Assert
        #expect(run.elapsed(at: Self.start + 999) == 50)
        #expect(run.paused(at: Self.start + 999) == 350)
    }

    // MARK: Coaching

    @Test func leavingAStepTakesItsHelpAndMissesWithIt() throws {
        // Arrange: three misses on the song bring help
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 10)
        try run.record(.clean, countIn: .notUnderWay)  // the cold run
        for _ in 0..<3 { try run.record(.miss, countIn: .notUnderWay) }
        #expect(run.coach.help != .hidden)

        // Act: on to eyes closed and back
        try run.go(to: 2, at: Self.start + 60)
        try run.go(to: 1, at: Self.start + 70)

        // Assert
        #expect(run.coach.help == .hidden)
        #expect(run.coach.missesInARow == 0)
    }

    @Test func helpOnAStepWithoutTheSongCantActOnAPlayer() {
        // Arrange: the warm-up plays no song
        var coach = RepCoach(for: .warmUp)

        // Act
        coach.ask(.stuck)

        // Assert
        guard case .offered(_, let suggestions, _) = coach.help else {
            Issue.record("no help offered")
            return
        }
        #expect(suggestions.allSatisfy { $0.action == nil })
    }

    /// With no tempo known for the song, by a share of its full speed,
    /// never a BPM guessed from a typical song.
    @Test func helpOnTheSongCanSlowItDown() {
        // Arrange
        var coach = RepCoach(for: .song)

        // Act
        coach.ask(.stuck)

        // Assert
        guard case .offered(_, let suggestions, _) = coach.help else {
            Issue.record("no help offered")
            return
        }
        #expect(suggestions.contains { $0.action == .slowDown(.shareOfFullSpeed(0.1)) })
        #expect(suggestions.contains { $0.text == "Slow down 10%." })
    }

    @Test func helpSlowsASongDownByAShareOfItsFullSpeed() throws {
        // Arrange: on the song step of a song whose full speed is 184
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 60)
        run.songPlays(atFullSpeed: 184)

        // Act
        try run.askForHelp(.stuck)

        // Assert: 10 BPM at 100 is 18 at 184
        guard case .offered(_, let suggestions, _) = run.coach.help else {
            Issue.record("no help offered")
            return
        }
        #expect(suggestions.contains(Suggestion(.slowDownBy, action: .slowDown(.bpm(18)))))
    }

    @Test func aSuggestionIsTakenOnceAndOnlyWhenOffered() throws {
        // Arrange
        var coach = RepCoach(for: .song)
        let suggestion = Suggestion(.slowDown)

        // Act & Assert
        #expect(throws: RepCoach.HelpFailure.noHelpOffered) { try coach.take(suggestion) }
        coach.ask(.tense)
        #expect(throws: RepCoach.HelpFailure.notOffered) {
            try coach.take(Suggestion(.hearItFirst))
        }
        try coach.take(suggestion)
        #expect(throws: RepCoach.HelpFailure.alreadyTaken) { try coach.take(suggestion) }
    }

    // MARK: Review fixes

    @Test func aStepOnlyPassedThroughIsntPaced() throws {
        // Arrange: straight through the song to eyes closed
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 60)
        try run.go(to: 2, at: Self.start + 60)

        // Act
        try run.finish(at: Self.start + 120)

        // Assert: the song had no time in it to judge
        #expect(run.pacedSeconds == [60, nil, 60])
    }

    @Test func aStepSkippedWithTwoQuickPressesIsntPaced() throws {
        // Arrange: Next, then Next again a moment later, as a person does
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 60)
        try run.go(to: 2, at: Self.start + 60.2)

        // Act
        try run.finish(at: Self.start + 120)

        // Assert: the song's fraction of a second isn't paced
        let paced = run.pacedSeconds
        #expect(paced.count == 3)
        #expect(paced[0] == 60)
        #expect(paced[1] == nil)
        #expect(abs((paced[2] ?? 0) - 59.8) < 0.001)
    }

    @Test func aStepVisitedOnlyWhilePausedIsntPaced() throws {
        // Arrange
        var run = try Self.run()
        try run.pause(at: Self.start + 30)
        try run.go(to: 1, at: Self.start + 40)
        try run.go(to: 2, at: Self.start + 50)
        try run.resume(at: Self.start + 60)

        // Act
        try run.finish(at: Self.start + 90)

        // Assert
        #expect(run.pacedSeconds == [30, nil, 30])
    }

    @Test func aMomentGivenOutOfOrderTakesNoTimeAway() throws {
        // Arrange
        var run = try Self.run()

        // Act: a step change dated before the session began
        try run.go(to: 1, at: Self.start - 10)

        // Assert: nothing negative
        #expect(run.seconds(inStep: 0, at: Self.start) == 0)
        #expect(run.seconds(inStep: 1, at: Self.start - 20) == 0)
        #expect(run.elapsed(at: Self.start - 20) == 0)
    }

    @Test func theChimeIsDueOnlyOnceTheStepIsOver() throws {
        // Arrange
        var run = try Self.run()

        // Act & Assert: reading it changes nothing until it's ticked
        #expect(!run.isChimeDue(at: Self.start + 60))
        #expect(run.isChimeDue(at: Self.start + 120))
        #expect(run.isChimeDue(at: Self.start + 121))
        #expect(run.tick(at: Self.start + 121) == 0)
        #expect(!run.isChimeDue(at: Self.start + 122))
    }

    @Test func missesBringTheirHelpWhateverIsShowing() {
        // Arrange: "feeling tense" showing on the warm-up
        var coach = RepCoach(for: .warmUp)
        coach.ask(.tense)

        // Act: three misses
        let results = (0..<3).map { _ in coach.record(.miss) }

        // Assert
        #expect(results.last??.broughtHelp == true)
        #expect(coach.help.reason == .missesInARow)
    }

    @Test func puttingTenseHelpAwayKeepsTheMissesCounting() {
        // Arrange
        var coach = RepCoach(for: .warmUp)
        coach.record(.miss)
        coach.record(.miss)
        coach.ask(.tense)

        // Act
        coach.dismissHelp()

        // Assert: one more miss brings the misses help
        #expect(coach.missesInARow == 2)
        #expect(coach.record(.miss)?.broughtHelp == true)
    }

    @Test func cleanInARowCantSpanSteps() throws {
        // Arrange: two clean on the warm-up
        var run = try Self.run()
        try run.record(.clean, countIn: .notUnderWay)
        try run.record(.clean, countIn: .notUnderWay)

        // Act: away and back
        try run.go(to: 1, at: Self.start + 10)
        try run.go(to: 0, at: Self.start + 20)

        // Assert: the streak starts again; the best is kept
        #expect(run.coach.streak == 0)
        #expect(run.coach.bestStreak == 2)
    }
}

/// A run's count of clean in a row as what the song plays over changes:
/// only a run taken starts it again, and a loop saved as a section keeps it.
struct SessionRunCountTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)

    /// Warm-up 2 min, then the song 5 min.
    private static func run() throws -> SessionRun {
        SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.drill(.warmUp), minutes: 2),
                PlannedStep(.song(.whole(songA)), minutes: 5),
            ]).approve(),
            at: start)
    }

    @Test func aRunRefusedWhilePausedDoesntStartTheCountAgain() throws {
        // Arrange: on the song, its cold run and three clean of it, paused
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 10)
        for _ in 0...3 { try run.record(.clean, over: .wholeSong, countIn: .notUnderWay) }
        try run.pause(at: Self.start + 20)

        // Act: Clean over the chorus, by a pedal, refused; then resumed
        #expect(throws: SessionRun.Failure.notRunning) {
            try run.record(
                .clean, over: .section(id: .chorus, name: "Chorus", loop: 2...4),
                countIn: .notUnderWay)
        }
        try run.resume(at: Self.start + 30)

        // Assert: the song's count goes on
        #expect(run.coach.streak(over: .wholeSong) == 3)
    }

    @Test func aLoopSavedAsASectionCarriesTheStepsRunsOver() throws {
        // Arrange: on the song, its cold run, then two clean over a loop
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 10)
        try run.record(.clean, over: .wholeSong, countIn: .notUnderWay)
        let loop = PlayedStretch.loop(LoopedPassage(seconds: 4...8, leeway: 2))
        for _ in 1...2 { try run.record(.clean, over: loop, countIn: .notUnderWay) }

        // Act
        let riff = PlayedStretch.section(id: .riff, name: "Riff", loop: 4...8)
        let carried = run.carryRuns(from: loop, to: riff)

        // Assert
        #expect(carried == 2)
        #expect(run.coach.streak(over: riff) == 2)
    }
}

/// The seconds a run spent tuning, which its session's practiced time
/// leaves out.
struct SessionRunTuningTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)

    /// A run that tunes for five minutes, then warms up for two.
    private static func tuneThenWarmUp() throws -> SessionRun {
        SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.tune, minutes: 5), PlannedStep(.drill(.warmUp), minutes: 2),
            ]).approve(),
            at: start)
    }

    @Test func tuningIsTheTimeInTheTuneStep() throws {
        // Arrange: two minutes tuning, then the warm-up
        var run = try Self.tuneThenWarmUp()
        try run.go(to: 1, at: Self.start + 120)

        // Act
        try run.finish(at: Self.start + 240)

        // Assert: the warm-up's two minutes aren't tuning
        #expect(run.tuningSeconds == 120)
    }

    @Test func tuningCutShortByAStopIsTuningStill() throws {
        // Arrange: tuning, half a minute of it paused
        var run = try Self.tuneThenWarmUp()
        try run.pause(at: Self.start + 60)
        try run.resume(at: Self.start + 90)
        try run.askToStop(at: Self.start + 150)

        // Act
        try run.stop()

        // Assert: two minutes tuned, though not paced
        #expect(run.tuningSeconds == 120)
        #expect(run.pacedSeconds == [nil, nil])
    }
}
