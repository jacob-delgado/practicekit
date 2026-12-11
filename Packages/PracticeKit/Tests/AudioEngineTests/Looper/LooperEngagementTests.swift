import AudioEngine
import Testing

/// The looper in the rig: it starts only in a rig that plays, waits with
/// its layers as the rig stops, and plays on as it starts.
struct LooperEngagementTests {
    @Test func theLooperStartsInARigThatPlays() throws {
        // Arrange
        var engagement = LooperEngagement.off

        // Act
        try engagement.start(rigPlaying: true)

        // Assert
        #expect(engagement == .engaged(droppedLayer: false))
    }

    @Test func theLooperStaysOffInARigThatCantPlay() {
        // Arrange: the amp refused to start
        var engagement = LooperEngagement.off

        // Act & Assert
        #expect(throws: LooperEngagement.Refusal.rigNotPlaying) {
            try engagement.start(rigPlaying: false)
        }
        #expect(engagement == .off)
    }

    @Test func aLooperOnAlreadyRefusesToStartAgain() {
        // Arrange
        var engagement = LooperEngagement.engaged(droppedLayer: true)

        // Act & Assert
        #expect(throws: LooperEngagement.Refusal.alreadyOn) {
            try engagement.start(rigPlaying: true)
        }
        #expect(engagement == .engaged(droppedLayer: true))
    }

    @Test(arguments: [LooperEngagement.engaged(droppedLayer: false), .engaged(droppedLayer: true)])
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
    ) throws {
        // Arrange
        var engagement = LooperEngagement.off
        try engagement.start(rigPlaying: true)

        // Act
        let waits = engagement.rigStopped(at: phase)

        // Assert: it waits, in the rig, its layers kept
        #expect(waits)
        #expect(engagement == .engaged(droppedLayer: dropped))
        #expect(engagement.isOn)
    }

    @Test func theRigPlayingAgainPlaysTheLooperOnWithNothingLeftOut() {
        // Arrange: a layer left out as the amp went off
        var engagement = LooperEngagement.engaged(droppedLayer: true)

        // Act
        let playsOn = engagement.rigStarted()

        // Assert
        #expect(playsOn)
        #expect(engagement == .engaged(droppedLayer: false))
    }

    @Test func aLooperOffIgnoresTheRig() {
        // Arrange
        var engagement = LooperEngagement.off

        // Act
        let waits = engagement.rigStopped(at: .recording)
        let playsOn = engagement.rigStarted()

        // Assert
        #expect(!waits)
        #expect(!playsOn)
        #expect(engagement == .off)
    }
}
