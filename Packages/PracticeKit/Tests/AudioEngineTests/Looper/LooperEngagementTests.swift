import AudioEngine
import Testing

/// The looper in the rig: it starts only in a rig that plays, waits with
/// its layers as the rig stops, and plays on as it starts. It counts the
/// rig's stops, so one it never saw, stopped and started again before it
/// looked, still leaves out the layer it cut.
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
    func stoppingTakesTheLooperOutOfTheRig(engagement: LooperEngagement) throws {
        // Arrange
        var stopped = engagement

        // Act
        try stopped.stop()

        // Assert
        #expect(stopped == .off)
        #expect(!stopped.isOn)
    }

    @Test func aLooperOffRefusesToStop() {
        // Arrange
        var engagement = LooperEngagement.off

        // Act & Assert
        #expect(throws: LooperEngagement.Refusal.alreadyOff) { try engagement.stop() }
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

    @Test func aLooperOffIgnoresTheRig() {
        // Arrange
        var engagement = LooperEngagement.off

        // Act
        let stopped = engagement.followRig(stops: 1, playing: false, at: .recording)
        let started = engagement.followRig(stops: 1, playing: true, at: .recording)

        // Assert
        #expect(stopped == .unchanged)
        #expect(started == .unchanged)
        #expect(engagement == .off)
    }
}
