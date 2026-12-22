import AudioEngine
import Testing

/// A take of a session's run (Record this run for your teacher) as the
/// song's player arms, starts, marks and ends it.
struct SongPlaybackRunTests {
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

    @Test(arguments: [SongPlayback.paused(.armed), .playing(.waiting(.armed))])
    func aRunWhoseInputCantStartPausesUnmade(_ playback: SongPlayback) throws {
        // Arrange: the run started
        var changed = playback
        try changed.startTheRun(answering: .playing(0))

        // Act: the input refused
        try changed.runFailedToStart()

        // Assert
        #expect(changed == .paused(.off))
    }

    @Test func pausingInTheRunsCountInArmsItAgainUnmade() throws {
        // Arrange
        var playback = SongPlayback.playing(.run(.playing(0)))

        // Act
        let ending = try playback.pauseCountingIn()

        // Assert
        #expect(ending == .takeUnmade)
        #expect(playback == .paused(.armed))
    }

    @Test(arguments: [
        (
            SongPlayback.playing(.take(.playing(0))), SongPlayback.paused(.off),
            SongPlayback.TakeEnding.takeEnds
        ),
        (.playing(.waiting(.arming)), .paused(.arming), .noTake),
    ])
    func pausingInACountInNotTheRunsPausesAsEver(
        playback: SongPlayback, paused: SongPlayback, ending: SongPlayback.TakeEnding
    ) throws {
        // Arrange
        var changed = playback

        // Act
        let ended = try changed.pauseCountingIn()

        // Assert
        #expect(ended == ending)
        #expect(changed == paused)
    }

    @Test(arguments: [RecordingAlong.Pass.playing(0), .playing(2), .firstAgain(after: 3)])
    func movingInTheRunsCountInCountsItInAgainRecorded(pass: RecordingAlong.Pass) {
        // Arrange
        var playback = SongPlayback.playing(.run(pass))

        // Act
        let move = playback.movedCountingIn()

        // Assert
        #expect(move == .runCountsInAgain)
        #expect(playback == .playing(.run(pass)))
    }

    @Test(arguments: [
        (
            SongPlayback.playing(.take(.playing(0))), SongPlayback.playing(.waiting(.off)),
            SongPlayback.MoveCountingIn.takeEnds
        ),
        (.playing(.waiting(.armed)), .playing(.waiting(.armed)), .noTake),
        (.playing(.waiting(.off)), .playing(.waiting(.off)), .noTake),
    ])
    func movingInACountInNotTheRunsMovesAsEver(
        playback: SongPlayback, moved: SongPlayback, move: SongPlayback.MoveCountingIn
    ) {
        // Arrange
        var changed = playback

        // Act
        let made = changed.movedCountingIn()

        // Assert
        #expect(made == move)
        #expect(changed == moved)
    }

    /// A loop set, cleared or moved in the run's count-in, none of the
    /// song heard yet: the run is counted in again, recorded on through
    /// the passes heard so far, `heard`, into the new loop's first, as
    /// its passes are counted again from none.
    @Test(arguments: [
        (RecordingAlong.Pass.playing(0), 0), (.playing(2), 2), (.firstAgain(after: 3), 3),
    ])
    func changingTheLoopInTheRunsCountInCountsItInAgainRecorded(
        pass: RecordingAlong.Pass, heard: Int
    ) {
        // Arrange
        var playback = SongPlayback.playing(.run(pass))

        // Act
        let change = playback.loopChangedCountingIn()
        let beforeTheCountFalls = playback.loopPlayed(times: heard)
        let asItFalls = playback.loopPlayed(times: 0)

        // Assert
        #expect(change == .runCountsInAgain)
        #expect(beforeTheCountFalls == nil)
        #expect(asItFalls == nil)
        #expect(playback == .playing(.run(.playing(0))))
    }

    @Test(arguments: [
        (
            SongPlayback.playing(.take(.playing(0))), SongPlayback.playing(.waiting(.off)),
            SongPlayback.MoveCountingIn.takeEnds
        ),
        (.playing(.waiting(.armed)), .playing(.waiting(.armed)), .noTake),
        (.playing(.waiting(.off)), .playing(.waiting(.off)), .noTake),
    ])
    func changingTheLoopInACountInNotTheRunsChangesItAsEver(
        playback: SongPlayback, changed: SongPlayback, change: SongPlayback.MoveCountingIn
    ) {
        // Arrange
        var playing = playback

        // Act
        let made = playing.loopChangedCountingIn()

        // Assert
        #expect(made == change)
        #expect(playing == changed)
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
}
