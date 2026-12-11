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
        #expect(playback == .playing(.off))
    }

    @Test func playWhileTheRunsTakeIsArmingPlaysOnArming() throws {
        // Arrange
        var playback = SongPlayback.paused(.arming)

        // Act
        _ = try playback.play(after: nil)

        // Assert
        #expect(playback == .playing(.arming))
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
        var playback = SongPlayback.playing(.off)

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.playing) { try playback.play(after: nil) }
    }

    @Test(arguments: [
        (RecordingAlong.off, SongPlayback.RunTake.off),
        (.arming, .arming),
        (.armed, .armed),
    ])
    func pausingKeepsWhatWaitsForTheRun(
        along: RecordingAlong, waiting: SongPlayback.RunTake
    ) throws {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let endsTake = try playback.pause()

        // Assert
        #expect(!endsTake)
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
        #expect(endsTake)
        #expect(playback == .paused(.off))
    }

    @Test func pausingWhilePausedIsRefused() {
        // Arrange
        var playback = SongPlayback.paused(.armed)

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.paused) { _ = try playback.pause() }
        #expect(playback == .paused(.armed))
    }

    @Test(arguments: [SongPlayback.RunTake.off, .arming])
    func recordingWhilePausedPlaysTheTake(_ waiting: SongPlayback.RunTake) throws {
        // Arrange
        var playback = SongPlayback.paused(waiting)

        // Act
        let from = try playback.beginTake(answering: .firstAgain(after: 3), after: .passesDone)

        // Assert
        #expect(from == .loopStart)
        #expect(playback == .playing(.take(.firstAgain(after: 3))))
    }

    @Test(arguments: [RecordingAlong.off, .arming])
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
        (.playing(.armed), .runArmed),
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
        #expect(playback == .playing(.off))
    }

    @Test(arguments: [SongPlayback.paused(.off), .playing(.off), .playing(.armed)])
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
        #expect(!endsTake)
        #expect(playback == .playing(.take(.playing(0))))
    }

    @Test(arguments: [RecordingAlong.take(.playing(1)), .run(.playing(1))])
    func aTakeEndsAsTheLoopMovesOnFromItsPass(_ along: RecordingAlong) {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let endsTake = playback.loopPlayed(times: 2)

        // Assert
        #expect(endsTake)
        #expect(playback == .playing(.off))
    }

    @Test(arguments: [SongPlayback.paused(.armed), .playing(.arming), .playing(.off)])
    func theLoopWrappingLeavesWhatIsntATake(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act
        let endsTake = changed.loopPlayed(times: 4)

        // Assert
        #expect(!endsTake)
        #expect(changed == playback)
    }

    @Test(arguments: [RecordingAlong.take(.firstAgain(after: 3)), .run(.playing(0))])
    func aTakeEndsWhereThePersonMovesTheSong(_ along: RecordingAlong) {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let endsTake = playback.movedElsewhere()

        // Assert
        #expect(endsTake)
        #expect(playback == .playing(.off))
    }

    @Test(arguments: [SongPlayback.paused(.armed), .playing(.arming), .playing(.off)])
    func movingTheSongLeavesWhatIsntATake(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act
        let endsTake = changed.movedElsewhere()

        // Assert
        #expect(!endsTake)
        #expect(changed == playback)
    }

    @Test(arguments: [
        (SongPlayback.paused(.off), SongPlayback.paused(.arming)),
        (.playing(.off), .playing(.arming)),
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
        (.playing(.arming), .runArmed),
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
        (.playing(.arming), true, .playing(.armed)),
        (.playing(.arming), false, .playing(.off)),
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
        (.playing(.armed), .playing(.off)),
    ])
    func disarmingTheRunLeavesItsTakeUnmade(playback: SongPlayback, disarmed: SongPlayback) throws {
        // Arrange
        var changed = playback

        // Act
        try changed.disarmTheRun()

        // Assert
        #expect(changed == disarmed)
    }

    @Test(arguments: [SongPlayback.paused(.armed), .playing(.armed)])
    func theArmedRunStartsPlayingAndRecording(_ playback: SongPlayback) throws {
        // Arrange
        var changed = playback

        // Act
        try changed.startTheRun(answering: .firstAgain(after: 2))

        // Assert
        #expect(changed == .playing(.run(.firstAgain(after: 2))))
    }

    @Test(arguments: [SongPlayback.paused(.arming), .playing(.off)])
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
        #expect(playback == .playing(.off))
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
        (SongPlayback.paused(.armed), SongPlayback.paused(.off), false),
        (.playing(.arming), .playing(.off), false),
        (.playing(.run(.playing(1))), .playing(.off), true),
    ])
    func endingTheRunUnmakesOrEndsItsTake(
        playback: SongPlayback, ended: SongPlayback, endsTake: Bool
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
        (SongPlayback.paused(.off), RecordingAlong.off),
        (.paused(.arming), .arming),
        (.paused(.armed), .armed),
        (.playing(.run(.playing(1))), .run(.playing(1))),
    ])
    func whatIsRecordedPlayingOrNot(playback: SongPlayback, recording: RecordingAlong) {
        // Act
        let along = playback.recording

        // Assert
        #expect(along == recording)
    }
}
