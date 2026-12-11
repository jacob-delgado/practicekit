import AudioEngine
import Testing

/// The song's player as the person drives it: Play, Pause, Record, a take
/// of the session's run, and the song stopping by itself, as the player's
/// model has done them.
struct SongPlaybackTests {
    @Test(arguments: [
        (PracticeRenderer.Halt?.none, SongPlayback.Start.whereItIs),
        (.endOfSong, .songStart),
        (.passesDone, .loopStart),
    ])
    func playStartsAgainOnceTheSongStoppedByItself(
        halt: PracticeRenderer.Halt?, start: SongPlayback.Start
    ) throws {
        // Arrange
        var playback = SongPlayback.paused(.off)

        // Act
        let from = try playback.play(after: halt)

        // Assert
        #expect(from == start)
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test func playWhileTheRunsTakeIsArmingPlaysOnArming() throws {
        // Arrange
        var playback = SongPlayback.paused(.arming)

        // Act
        _ = try playback.play(after: nil)

        // Assert
        #expect(playback == .playing(.waiting(.arming)))
    }

    @Test func playWithTheRunsTakeArmedIsLeftToStartTheRun() {
        // Arrange
        var playback = SongPlayback.paused(.armed)

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.runArmed) { try playback.play(after: nil) }
        #expect(playback == .paused(.armed))
    }

    @Test func playWhilePlayingIsRefused() {
        // Arrange
        var playback = SongPlayback.playing(.waiting(.off))

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.alreadyPlaying) { try playback.play(after: nil) }
    }

    @Test(arguments: [RecordingAlong.RunTake.off, .arming, .armed])
    func pausingKeepsWhatWaitsForTheRun(waiting: RecordingAlong.RunTake) throws {
        // Arrange
        var playback = SongPlayback.playing(.waiting(waiting))

        // Act
        let endsTake = try playback.pause()

        // Assert
        #expect(endsTake == .noTake)
        #expect(playback == .paused(waiting))
    }

    /// A take answers one stretch of playing: pausing, or the song
    /// stopping at its end or after the loop's times, ends it, the run's
    /// included, counting in or not.
    @Test(arguments: [RecordingAlong.take(.playing(0)), .run(.firstAgain(after: 3))])
    func pausingEndsATake(_ along: RecordingAlong) throws {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let endsTake = try playback.pause()

        // Assert
        #expect(endsTake == .takeEnds)
        #expect(playback == .paused(.off))
    }

    @Test func pausingWhilePausedIsRefused() {
        // Arrange
        var playback = SongPlayback.paused(.armed)

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.alreadyPaused) { _ = try playback.pause() }
        #expect(playback == .paused(.armed))
    }

    @Test(arguments: [RecordingAlong.RunTake.off, .arming])
    func recordingWhilePausedPlaysTheTake(_ waiting: RecordingAlong.RunTake) throws {
        // Arrange
        var playback = SongPlayback.paused(waiting)

        // Act
        let from = try playback.beginTake(answering: .firstAgain(after: 3), after: .passesDone)

        // Assert
        #expect(from == .loopStart)
        #expect(playback == .playing(.take(.firstAgain(after: 3))))
    }

    @Test(arguments: [RecordingAlong.waiting(.off), .waiting(.arming)])
    func recordingWhilePlayingRecordsOn(_ along: RecordingAlong) throws {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let from = try playback.beginTake(answering: .playing(2), after: nil)

        // Assert
        #expect(from == nil)
        #expect(playback == .playing(.take(.playing(2))))
    }

    @Test(arguments: [
        (SongPlayback.paused(.armed), SongPlayback.Refusal.runArmed),
        (.playing(.waiting(.armed)), .runArmed),
        (.playing(.take(.playing(0))), .recording),
        (.playing(.run(.playing(0))), .recording),
    ])
    func recordingIsLeftToTheRunArmedOrTheTakeRecorded(
        playback: SongPlayback, refusal: SongPlayback.Refusal
    ) {
        // Arrange
        var changed = playback

        // Act & Assert
        #expect(throws: refusal) {
            _ = try changed.beginTake(answering: .playing(0), after: nil)
        }
        #expect(changed == playback)
    }

    @Test(arguments: [RecordingAlong.take(.playing(1)), .run(.playing(1))])
    func stopRecordingEndsTheTakeAndPlaysOn(_ along: RecordingAlong) throws {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        try playback.endTake()

        // Assert
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test(arguments: [
        SongPlayback.paused(.off), .playing(.waiting(.off)), .playing(.waiting(.armed)),
    ])
    func stopRecordingWithNoTakeIsRefused(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.notRecording) { try changed.endTake() }
    }

    @Test func aTakeRecordsOnThroughItsPass() {
        // Arrange
        var playback = SongPlayback.playing(.take(.firstAgain(after: 3)))

        // Act
        let endsTake = playback.loopPlayed(times: 0)

        // Assert
        #expect(endsTake == .noTake)
        #expect(playback == .playing(.take(.playing(0))))
    }

    @Test(arguments: [RecordingAlong.take(.playing(1)), .run(.playing(1))])
    func aTakeEndsAsTheLoopMovesOnFromItsPass(_ along: RecordingAlong) {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let endsTake = playback.loopPlayed(times: 2)

        // Assert
        #expect(endsTake == .takeEnds)
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test(arguments: [
        SongPlayback.paused(.armed), .playing(.waiting(.arming)), .playing(.waiting(.off)),
    ])
    func theLoopWrappingLeavesWhatIsntATake(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act
        let endsTake = changed.loopPlayed(times: 4)

        // Assert
        #expect(endsTake == .noTake)
        #expect(changed == playback)
    }

    @Test(arguments: [RecordingAlong.take(.firstAgain(after: 3)), .run(.playing(0))])
    func aTakeEndsWhereThePersonMovesTheSong(_ along: RecordingAlong) {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let endsTake = playback.movedElsewhere()

        // Assert
        #expect(endsTake == .takeEnds)
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test(arguments: [
        SongPlayback.paused(.armed), .playing(.waiting(.arming)), .playing(.waiting(.off)),
    ])
    func movingTheSongLeavesWhatIsntATake(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act
        let endsTake = changed.movedElsewhere()

        // Assert
        #expect(endsTake == .noTake)
        #expect(changed == playback)
    }

    @Test(arguments: [
        (SongPlayback.paused(.off), SongPlayback.paused(.arming)),
        (.playing(.waiting(.off)), .playing(.waiting(.arming))),
    ])
    func askingForTheRunsTakeArmsIt(playback: SongPlayback, arming: SongPlayback) throws {
        // Arrange
        var changed = playback

        // Act
        try changed.armTheRun()

        // Assert
        #expect(changed == arming)
    }

    @Test(arguments: [
        (SongPlayback.paused(.armed), SongPlayback.Refusal.runArmed),
        (.playing(.waiting(.arming)), .runArmed),
        (.playing(.take(.playing(0))), .recording),
    ])
    func askingForTheRunsTakeTwiceOrWhileRecordingIsRefused(
        playback: SongPlayback, refusal: SongPlayback.Refusal
    ) {
        // Arrange
        var changed = playback

        // Act & Assert
        #expect(throws: refusal) { try changed.armTheRun() }
        #expect(changed == playback)
    }

    @Test(arguments: [
        (SongPlayback.paused(.arming), true, SongPlayback.paused(.armed)),
        (.paused(.arming), false, .paused(.off)),
        (.playing(.waiting(.arming)), true, .playing(.waiting(.armed))),
        (.playing(.waiting(.arming)), false, .playing(.waiting(.off))),
    ])
    func theMicrophonesAnswerArmsTheRunOrNot(
        playback: SongPlayback, allowed: Bool, answered: SongPlayback
    ) throws {
        // Arrange
        var changed = playback

        // Act
        try changed.microphoneAnswered(allowed: allowed)

        // Assert
        #expect(changed == answered)
    }

    /// Unchecked, or a take begun, while the microphone was asked for.
    @Test(arguments: [SongPlayback.paused(.off), .playing(.take(.playing(0)))])
    func aLateAnswerFromTheMicrophoneIsRefused(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.notArming) {
            try changed.microphoneAnswered(allowed: true)
        }
        #expect(changed == playback)
    }

    @Test(arguments: [
        (SongPlayback.paused(.armed), SongPlayback.paused(.off)),
        (.paused(.arming), .paused(.off)),
        (.playing(.waiting(.armed)), .playing(.waiting(.off))),
    ])
    func disarmingTheRunLeavesItsTakeUnmade(playback: SongPlayback, disarmed: SongPlayback) throws {
        // Arrange
        var changed = playback

        // Act
        try changed.disarmTheRun()

        // Assert
        #expect(changed == disarmed)
    }

    @Test(arguments: [SongPlayback.paused(.armed), .playing(.waiting(.armed))])
    func theArmedRunStartsPlayingAndRecording(_ playback: SongPlayback) throws {
        // Arrange
        var changed = playback

        // Act
        try changed.startTheRun(answering: .firstAgain(after: 2))

        // Assert
        #expect(changed == .playing(.run(.firstAgain(after: 2))))
    }

    @Test(arguments: [SongPlayback.paused(.arming), .playing(.waiting(.off))])
    func theRunStartsOnlyArmed(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.runNotArmed) {
            try changed.startTheRun(answering: .playing(0))
        }
        #expect(changed == playback)
    }

    @Test func markingTheRunEndsItsTake() throws {
        // Arrange
        var playback = SongPlayback.playing(.run(.playing(0)))

        // Act
        try playback.runMarked()

        // Assert
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test(arguments: [SongPlayback.playing(.take(.playing(0))), .paused(.armed)])
    func markingTheRunLeavesATakeNotTheRuns(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.notTheRun) { try changed.runMarked() }
        #expect(changed == playback)
    }

    @Test(arguments: [
        (SongPlayback.paused(.armed), SongPlayback.paused(.off), SongPlayback.TakeEnding.noTake),
        (.playing(.waiting(.arming)), .playing(.waiting(.off)), .noTake),
        (.playing(.run(.playing(1))), .playing(.waiting(.off)), .takeEnds),
    ])
    func endingTheRunUnmakesOrEndsItsTake(
        playback: SongPlayback, ended: SongPlayback, endsTake: SongPlayback.TakeEnding
    ) throws {
        // Arrange
        var changed = playback

        // Act
        let endedTake = try changed.endTheRun()

        // Assert
        #expect(changed == ended)
        #expect(endedTake == endsTake)
    }

    @Test(arguments: [SongPlayback.playing(.take(.playing(0))), .paused(.off)])
    func endingTheRunLeavesATakeNotTheRuns(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.notTheRun) { _ = try changed.endTheRun() }
        #expect(changed == playback)
    }

    @Test(arguments: [
        (SongPlayback.paused(.off), false, false),
        (.paused(.arming), true, false),
        (.paused(.armed), true, true),
        (.playing(.waiting(.off)), false, false),
        (.playing(.waiting(.armed)), true, true),
        (.playing(.take(.playing(1))), false, false),
        (.playing(.run(.playing(1))), true, false),
    ])
    func whatIsForTheRunPlayingOrNot(playback: SongPlayback, isForTheRun: Bool, isArmed: Bool) {
        // Act
        let forTheRun = playback.isForTheRun
        let armed = playback.isRunArmed

        // Assert
        #expect(forTheRun == isForTheRun)
        #expect(armed == isArmed)
    }

    @Test(arguments: [
        (SongPlayback.paused(.armed), false, false),
        (.playing(.waiting(.arming)), false, false),
        (.playing(.take(.playing(0))), true, false),
        (.playing(.run(.playing(0))), true, true),
    ])
    func whatIsRecordedPlayingOrNot(playback: SongPlayback, isRecording: Bool, isTheRun: Bool) {
        // Act
        let recording = playback.isRecording
        let run = playback.isTheRun

        // Assert
        #expect(recording == isRecording)
        #expect(run == isTheRun)
    }
}
