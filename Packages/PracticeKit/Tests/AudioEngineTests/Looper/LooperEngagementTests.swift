import AudioEngine
import Testing

/// The looper in the rig: it starts only in a rig that plays, waits with
/// its layers as the rig stops, and plays on as it starts. It counts the
/// rig's stops, so one it never saw, stopped and started again before it
/// looked, still leaves out the layer it cut. Stopped, it keeps its layers
/// out of the rig, as a hardware looper's Stop keeps its loop, until Clear.
struct LooperEngagementTests {
    @Test func theLooperStartsInARigThatPlays() throws {
        // Arrange
        var engagement = LooperEngagement.off

        // Act
        try engagement.start(rigPlaying: true, rigStops: 3)

        // Assert
        #expect(engagement == .engaged(droppedLayer: false, rigStopsSeen: 3))
    }

    @Test func theLooperStaysOffInARigThatCantPlay() {
        // Arrange: the amp refused to start
        var engagement = LooperEngagement.off

        // Act & Assert
        #expect(throws: LooperEngagement.Refusal.rigNotPlaying) {
            try engagement.start(rigPlaying: false, rigStops: 0)
        }
        #expect(engagement == .off)
    }

    @Test func aLooperOnAlreadyRefusesToStartAgain() {
        // Arrange
        var engagement = LooperEngagement.engaged(droppedLayer: true, rigStopsSeen: 1)

        // Act & Assert
        #expect(throws: LooperEngagement.Refusal.alreadyOn) {
            try engagement.start(rigPlaying: true, rigStops: 1)
        }
        #expect(engagement == .engaged(droppedLayer: true, rigStopsSeen: 1))
    }

    @Test(arguments: [
        LooperEngagement.engaged(droppedLayer: false, rigStopsSeen: 0),
        .engaged(droppedLayer: true, rigStopsSeen: 2),
    ])
    func stoppingTakesTheLooperOutOfTheRigKeepingItsLayers(
        engagement: LooperEngagement
    ) throws {
        // Arrange
        var stopped = engagement

        // Act
        let stopping = try stopped.stop(at: .looping, layers: 2)

        // Assert
        #expect(stopping == .keeps(layers: 2))
        #expect(stopped == .stopped)
        #expect(!stopped.isOn)
    }

    @Test func stoppingDuringAnOverdubKeepsItAsPlayedSoFar() throws {
        // Arrange
        var engagement = LooperEngagement.engaged(droppedLayer: false, rigStopsSeen: 0)

        // Act: Stop as an overdub records, as a looper punches out
        let stopping = try engagement.stop(at: .recording, layers: 1)

        // Assert: the first layer kept, and the overdub with it, for Undo
        #expect(stopping == .keeps(layers: 2))
        #expect(engagement == .stopped)
    }

    @Test func stoppingAnArmedOverdubCancelsIt() throws {
        // Arrange
        var engagement = LooperEngagement.engaged(droppedLayer: false, rigStopsSeen: 0)

        // Act: Stop as an overdub waits for the loop's top
        let stopping = try engagement.stop(at: .armed, layers: 1)

        // Assert: nothing was recorded, so only the first layer is kept
        #expect(stopping == .keeps(layers: 1))
        #expect(engagement == .stopped)
    }

    @Test(arguments: [LoopTrack.Phase.empty, .armed])
    func stoppingWithNothingRecordedTurnsTheLooperOff(phase: LoopTrack.Phase) throws {
        // Arrange
        var engagement = LooperEngagement.engaged(droppedLayer: false, rigStopsSeen: 0)

        // Act
        let stopping = try engagement.stop(at: phase, layers: 0)

        // Assert: nothing to keep, nothing to say
        #expect(stopping == .keepsNothing)
        #expect(engagement == .off)
    }

    @Test func stoppingDuringTheFirstRecordingCutsItShort() throws {
        // Arrange
        var engagement = LooperEngagement.engaged(droppedLayer: false, rigStopsSeen: 0)

        // Act
        let stopping = try engagement.stop(at: .recording, layers: 0)

        // Assert: off, the first loop cut short, which is said
        #expect(stopping == .cutFirstLoop)
        #expect(engagement == .off)
    }

    @Test(arguments: [LooperEngagement.off, .stopped])
    func aLooperOutOfTheRigRefusesToStop(engagement: LooperEngagement) {
        // Arrange
        var outside = engagement

        // Act & Assert
        #expect(throws: LooperEngagement.Refusal.alreadyOff) {
            try outside.stop(at: .looping, layers: 1)
        }
        #expect(outside == engagement)
    }

    @Test func aStoppedLooperGoesBackIntoARigThatPlays() throws {
        // Arrange
        var engagement = LooperEngagement.stopped

        // Act
        try engagement.start(rigPlaying: true, rigStops: 4)

        // Assert: in the rig, its layers to play on
        #expect(engagement == .engaged(droppedLayer: false, rigStopsSeen: 4))
        #expect(engagement.isOn)
    }

    @Test func aStoppedLooperKeepsItsLayersInARigThatCantPlay() {
        // Arrange
        var engagement = LooperEngagement.stopped

        // Act & Assert
        #expect(throws: LooperEngagement.Refusal.rigNotPlaying) {
            try engagement.start(rigPlaying: false, rigStops: 0)
        }
        #expect(engagement == .stopped)
    }

    @Test func clearingAStoppedLooperLetsItsLayersGo() throws {
        // Arrange
        var engagement = LooperEngagement.stopped

        // Act
        try engagement.clear()

        // Assert
        #expect(engagement == .off)
    }

    @Test func undoingAClearKeepsTheLayersStoppedAgain() throws {
        // Arrange: cleared
        var engagement = LooperEngagement.stopped
        try engagement.clear()

        // Act
        try engagement.undoClear()

        // Assert
        #expect(engagement == .stopped)
    }

    @Test(arguments: [
        (LooperEngagement.stopped, LooperEngagement.Refusal.keptAlready),
        (.engaged(droppedLayer: false, rigStopsSeen: 0), .alreadyOn),
    ])
    func undoingAClearIsRefusedWithLayersKeptOrInTheRig(
        engagement: LooperEngagement, refusal: LooperEngagement.Refusal
    ) {
        // Arrange
        var undone = engagement

        // Act & Assert
        #expect(throws: refusal) { try undone.undoClear() }
        #expect(undone == engagement)
    }

    @Test(arguments: [
        (LooperEngagement.off, LooperEngagement.Refusal.nothingKept),
        (.engaged(droppedLayer: false, rigStopsSeen: 0), .alreadyOn),
    ])
    func clearIsRefusedWithNothingKeptOrInTheRig(
        engagement: LooperEngagement, refusal: LooperEngagement.Refusal
    ) {
        // Arrange: in the rig, its render thread clears its layers
        var cleared = engagement

        // Act & Assert
        #expect(throws: refusal) { try cleared.clear() }
        #expect(cleared == engagement)
    }

    @Test(arguments: [
        (LoopTrack.Phase.empty, false), (.armed, true), (.recording, true), (.looping, false),
    ])
    func theRigStoppingLeavesOutALayerArmedOrBeingRecorded(
        phase: LoopTrack.Phase, dropped: Bool
    ) {
        // Arrange
        var engagement = LooperEngagement.engaged(droppedLayer: false, rigStopsSeen: 0)

        // Act
        let following = engagement.followRig(stops: 1, playing: false, at: phase)

        // Assert: it waits, in the rig, its layers kept
        #expect(following == .stopped(droppedLayer: dropped, playsAgain: false))
        #expect(engagement == .engaged(droppedLayer: dropped, rigStopsSeen: 1))
    }

    @Test(arguments: [1, 2])
    func aStopUnseenBeforeTheRigPlayedAgainStillLeavesOutTheLayer(stops: Int) {
        // Arrange
        var engagement = LooperEngagement.engaged(droppedLayer: false, rigStopsSeen: 0)

        // Act: stopped and started again before the looper looked
        let following = engagement.followRig(stops: stops, playing: true, at: .recording)

        // Assert: left out, and playing on with nothing to show
        #expect(following == .stopped(droppedLayer: true, playsAgain: true))
        #expect(engagement == .engaged(droppedLayer: false, rigStopsSeen: stops))
    }

    @Test func theRigPlayingAgainPlaysTheLooperOnWithNothingLeftOut() {
        // Arrange: a layer left out as the amp went off
        var engagement = LooperEngagement.engaged(droppedLayer: true, rigStopsSeen: 1)

        // Act
        let following = engagement.followRig(stops: 1, playing: true, at: .looping)

        // Assert
        #expect(following == .plays)
        #expect(engagement == .engaged(droppedLayer: false, rigStopsSeen: 1))
    }

    @Test func theRigStillStoppedChangesNothing() {
        // Arrange: waiting, a layer left out
        var engagement = LooperEngagement.engaged(droppedLayer: true, rigStopsSeen: 1)

        // Act: the rig can't play now, for another reason
        let following = engagement.followRig(stops: 1, playing: false, at: .looping)

        // Assert
        #expect(following == .unchanged)
        #expect(engagement == .engaged(droppedLayer: true, rigStopsSeen: 1))
    }

    @Test(arguments: [LooperEngagement.off, .stopped])
    func aLooperOutOfTheRigIgnoresTheRig(outside: LooperEngagement) {
        // Arrange
        var engagement = outside

        // Act
        let stopped = engagement.followRig(stops: 1, playing: false, at: .recording)
        let started = engagement.followRig(stops: 1, playing: true, at: .recording)

        // Assert
        #expect(stopped == .unchanged)
        #expect(started == .unchanged)
        #expect(engagement == outside)
    }
}
