import AudioEngine
import Testing

/// The looper in the rig: it starts only in a rig that plays, waits with
/// its layers as the rig stops, and plays on as it starts.
struct LooperPowerTests {
    @Test func theLooperStartsInARigThatPlays() throws {
        // Arrange
        var power = LooperPower.off

        // Act
        try power.start(rigPlaying: true)

        // Assert
        #expect(power == .engaged(droppedLayer: false))
        #expect(power.plays(rigPlaying: true))
    }

    @Test func theLooperStaysOffInARigThatCantPlay() {
        // Arrange: the amp refused to start
        var power = LooperPower.off

        // Act & Assert
        #expect(throws: LooperPower.Refusal.rigNotPlaying) { try power.start(rigPlaying: false) }
        #expect(power == .off)
    }

    @Test func aLooperOnAlreadyRefusesToStartAgain() {
        // Arrange
        var power = LooperPower.engaged(droppedLayer: true)

        // Act & Assert
        #expect(throws: LooperPower.Refusal.alreadyOn) { try power.start(rigPlaying: true) }
        #expect(power == .engaged(droppedLayer: true))
    }

    @Test(arguments: [LooperPower.engaged(droppedLayer: false), .engaged(droppedLayer: true)])
    func stoppingTakesTheLooperOutOfTheRig(power: LooperPower) throws {
        // Arrange
        var stopped = power

        // Act
        try stopped.stop()

        // Assert
        #expect(stopped == .off)
        #expect(!stopped.plays(rigPlaying: true))
    }

    @Test func aLooperOffRefusesToStop() {
        // Arrange
        var power = LooperPower.off

        // Act & Assert
        #expect(throws: LooperPower.Refusal.alreadyOff) { try power.stop() }
    }

    @Test(arguments: [
        (LoopTrack.Phase.empty, false), (.armed, true), (.recording, true), (.looping, false),
    ])
    func theRigStoppingLeavesOutALayerArmedOrBeingRecorded(
        phase: LoopTrack.Phase, dropped: Bool
    ) throws {
        // Arrange
        var power = LooperPower.off
        try power.start(rigPlaying: true)

        // Act
        let waits = power.rigStopped(at: phase)

        // Assert: it waits, in the rig, its layers kept
        #expect(waits)
        #expect(power == .engaged(droppedLayer: dropped))
        #expect(power.isOn)
        #expect(!power.plays(rigPlaying: false))
    }

    @Test func theRigPlayingAgainPlaysTheLooperOnWithNothingLeftOut() {
        // Arrange: a layer left out as the amp went off
        var power = LooperPower.engaged(droppedLayer: true)

        // Act
        let playsOn = power.rigStarted()

        // Assert
        #expect(playsOn)
        #expect(power == .engaged(droppedLayer: false))
        #expect(power.plays(rigPlaying: true))
    }

    @Test func aLooperOffIgnoresTheRig() {
        // Arrange
        var power = LooperPower.off

        // Act
        let waits = power.rigStopped(at: .recording)
        let playsOn = power.rigStarted()

        // Assert
        #expect(!waits)
        #expect(!playsOn)
        #expect(power == .off)
    }
}
