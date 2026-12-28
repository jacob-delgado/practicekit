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
        let outcome = try playback.play(after: halt)

        // Assert
        #expect(outcome == .play(from: start))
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

    @Test func playWithTheRunsTakeArmedIsLeftToStartTheRun() throws {
        // Arrange
        var playback = SongPlayback.paused(.armed)

        // Act
        let outcome = try playback.play(after: nil)

        // Assert
        #expect(outcome == .startTheRun)
        #expect(playback == .paused(.armed))
    }

    @Test func playWhilePlayingIsRefused() {
        // Arrange
        var playback = SongPlayback.playing(.waiting(.off))

        // Act & Assert
        #expect(throws: SongPlayback.Refusal.alreadyPlaying) { try playback.play(after: nil) }
        #expect(playback == .playing(.waiting(.off)))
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
    func recordingWhilePausedPlaysTheTake(_ waiting: RecordingAlong.RunTake) {
        // Arrange
        var playback = SongPlayback.paused(waiting)

        // Act
        let outcome = playback.record(answering: .firstAgain(after: 3), after: .passesDone)

        // Assert
        #expect(outcome == .takeBegins(playingFrom: .loopStart, replacing: waiting))
        #expect(playback == .playing(.take(.firstAgain(after: 3))))
    }

    @Test(arguments: [RecordingAlong.RunTake.off, .arming])
    func recordingWhilePlayingRecordsOn(_ waiting: RecordingAlong.RunTake) {
        // Arrange
        var playback = SongPlayback.playing(.waiting(waiting))

        // Act
        let outcome = playback.record(answering: .playing(2), after: nil)

        // Assert
        #expect(outcome == .takeBegins(playingFrom: nil, replacing: waiting))
        #expect(playback == .playing(.take(.playing(2))))
    }

    @Test(arguments: [SongPlayback.paused(.armed), .playing(.waiting(.armed))])
    func recordingWithTheRunsTakeArmedIsLeftToStartTheRun(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act
        let outcome = changed.record(answering: .playing(0), after: nil)

        // Assert
        #expect(outcome == .startTheRun)
        #expect(changed == playback)
    }

    @Test(arguments: [RecordingAlong.take(.playing(1)), .run(.playing(1))])
    func recordingWhileRecordingEndsTheTakeAndPlaysOn(_ along: RecordingAlong) {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let outcome = playback.record(answering: .playing(0), after: nil)

        // Assert
        #expect(outcome == .takeEnds)
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test(arguments: [
        (SongPlayback.paused(.arming), RecordingAlong.Pass.firstAgain(after: 3)),
        (.playing(.waiting(.off)), .playing(2)),
    ])
    func aTakeWhoseInputCantStartLeavesWhatWaitedBefore(
        playback: SongPlayback, pass: RecordingAlong.Pass
    ) throws {
        // Arrange: Record pressed
        var changed = playback
        let outcome = changed.record(answering: pass, after: nil)
        guard case .takeBegins(let start, let replaced) = outcome else {
            Issue.record("Record began no take: \(outcome)")
            return
        }

        // Act: the input refused
        try changed.takeFailedToStart(playingFrom: start, replacing: replaced)

        // Assert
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
        #expect(changed == playback)
    }

    @Test func aTakeRecordsOnThroughItsPass() {
        // Arrange
        var playback = SongPlayback.playing(.take(.firstAgain(after: 3)))

        // Act
        let ending = playback.loopPlayed(times: 0)

        // Assert
        #expect(ending == nil)
        #expect(playback == .playing(.take(.playing(0))))
    }

    @Test(arguments: [RecordingAlong.take(.playing(1)), .run(.playing(1))])
    func aTakeEndsAtTheLoopsEndAsTheLoopMovesOnFromItsPass(_ along: RecordingAlong) {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let ending = playback.loopPlayed(times: 2)

        // Assert
        #expect(ending == .atTheLoopsEnd)
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test(arguments: [RecordingAlong.take(.playing(1)), .run(.playing(1))])
    func aTakeEndsWhereTheSongIsAsANewLoopCountsItsPassesAgain(_ along: RecordingAlong) {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let ending = playback.loopPlayed(times: 0)

        // Assert
        #expect(ending == .whereTheSongIs)
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test(arguments: [
        SongPlayback.paused(.armed), .playing(.waiting(.arming)), .playing(.waiting(.off)),
    ])
    func theLoopWrappingLeavesWhatIsntATake(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act
        let ending = changed.loopPlayed(times: 4)

        // Assert
        #expect(ending == nil)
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

    /// A change of the speed or the pitch, as Slower, Key Up or Match
    /// Your Tuner makes: the run's take as any other.
    @Test(arguments: [
        RecordingAlong.take(.playing(0)), .take(.firstAgain(after: 3)), .run(.playing(0)),
    ])
    func aTakeEndsWhereTheSongPlaysAtAnotherSpeedOrPitch(_ along: RecordingAlong) {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let endsTake = playback.playedOtherwise()

        // Assert
        #expect(endsTake == .takeEnds)
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test(arguments: [
        SongPlayback.paused(.armed), .paused(.off), .playing(.waiting(.arming)),
        .playing(.waiting(.off)),
    ])
    func playingAtAnotherSpeedOrPitchLeavesWhatIsntATake(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act
        let endsTake = changed.playedOtherwise()

        // Assert
        #expect(endsTake == .noTake)
        #expect(changed == playback)
    }

    /// A change of the loop, as setting, clearing or nudging it makes,
    /// in the loop's first pass as in any other.
    @Test(arguments: [
        RecordingAlong.take(.playing(0)), .take(.playing(2)), .take(.firstAgain(after: 3)),
        .run(.playing(0)),
    ])
    func aTakeEndsWhereTheLoopChangesInAnyPass(_ along: RecordingAlong) {
        // Arrange
        var playback = SongPlayback.playing(along)

        // Act
        let endsTake = playback.loopChanged()

        // Assert
        #expect(endsTake == .takeEnds)
        #expect(playback == .playing(.waiting(.off)))
    }

    @Test(arguments: [
        SongPlayback.paused(.armed), .playing(.waiting(.arming)), .playing(.waiting(.off)),
    ])
    func changingTheLoopLeavesWhatIsntATake(_ playback: SongPlayback) {
        // Arrange
        var changed = playback

        // Act
        let endsTake = changed.loopChanged()

        // Assert
        #expect(endsTake == .noTake)
        #expect(changed == playback)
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
