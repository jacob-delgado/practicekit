import AVFAudio
import AudioEngine
import PracticeVocabulary
import Testing

/// A stereo pedal or modeler in an interface's inputs 1 and 2, Settings
/// choosing them together: My Pedal's Sound plays its two sides as they
/// are, the amp hears them folded to one, their average, as a mono amp
/// would, and its meter shows the louder side, which clips first.
@MainActor
struct RigStereoPairTests {
    /// A rig that changes nothing it hears: every pedal off, the amp
    /// clean and flat, no cabinet. What it plays is what it heard.
    private static var flat: Rig {
        var rig = Rig(name: "Flat")
        rig.room.isOn = false
        rig.amp.gain = 0
        rig.cabinet = .direct
        return rig
    }

    /// A pedal's sides, one at 0.6 and the other silent, each way round:
    /// their average, 0.3, is told apart from either side alone, at 0.6 or
    /// none, or turned down, which (0.5, 0.2)'s 0.35 was not, being the
    /// left at -3 dB too.
    private nonisolated static let oneSideSilent: [(Float, Float)] = [(0.6, 0), (0, 0.6)]

    @Test func myPedalsSoundPlaysThePairInStereo() throws {
        // Arrange: the pedal's left side at 0.5 in input 1 and its right
        // at 0.2 in input 2, the pair chosen, the rig passing it through
        let interface = try TwoInputInterface(input1: 0.5, input2: 0.2)
        let rig = RigPlayer(engine: interface.engine)
        try rig.listen(on: .stereoPair)
        try rig.passThrough(true)
        try rig.start()

        // Act
        let played = try interface.play()

        // Assert: the pedal's left and right as they came
        #expect(abs(played.left - 0.5) < 0.02, "left \(played.left)")
        #expect(abs(played.right - 0.2) < 0.02, "right \(played.right)")
        rig.stop()
    }

    @Test(arguments: oneSideSilent)
    func theAmpHearsThePairFoldedToOne(input1: Float, input2: Float) throws {
        // Arrange: the pedal's sides, one silent, the pair chosen, played
        // through the flat rig
        let interface = try TwoInputInterface(input1: input1, input2: input2)
        let rig = RigPlayer(engine: interface.engine)
        rig.rig = Self.flat
        try rig.listen(on: .stereoPair)
        try rig.start()

        // Act
        let played = try interface.play()

        // Assert: their average, 0.3, centered, both sides alike
        #expect(abs(played.left - 0.3) < 0.02, "left \(played.left)")
        #expect(
            abs(played.left - played.right) < 0.01, "left \(played.left), right \(played.right)")
        rig.stop()
    }

    @Test(arguments: oneSideSilent)
    func switchingSoundsWhilePlayingTakesThePairInStereoOrFoldedAtOnce(
        input1: Float, input2: Float
    ) throws {
        // Arrange: the pedal's sides, one silent, the pair chosen, playing
        // through the flat rig
        let interface = try TwoInputInterface(input1: input1, input2: input2)
        let rig = RigPlayer(engine: interface.engine)
        rig.rig = Self.flat
        try rig.listen(on: .stereoPair)
        try rig.start()
        try interface.play()

        // Act: My Pedal's Sound chosen
        try rig.passThrough(true)
        let pedals = try interface.play()

        // Assert: still on, in stereo
        #expect(rig.isRunning, "still on")
        #expect(abs(pedals.left - input1) < 0.02, "left \(pedals.left)")
        #expect(abs(pedals.right - input2) < 0.02, "right \(pedals.right)")

        // Act: the rig chosen again
        try rig.passThrough(false)
        let amps = try interface.play()

        // Assert: still on, folded to one
        #expect(rig.isRunning, "still on")
        #expect(abs(amps.left - 0.3) < 0.02, "left \(amps.left)")
        #expect(abs(amps.left - amps.right) < 0.01, "left \(amps.left), right \(amps.right)")
        rig.stop()
    }

    @Test func oneInputChosenWhileThePairPlaysIsHeardAloneAtOnce() throws {
        // Arrange: the pedal's sides at 0.2 and 0.6, the pair chosen,
        // playing through the flat rig, folded to 0.4
        let interface = try TwoInputInterface(input1: 0.2, input2: 0.6)
        let rig = RigPlayer(engine: interface.engine)
        rig.rig = Self.flat
        try rig.listen(on: .stereoPair)
        try rig.start()
        try interface.play()

        // Act: input 2 chosen in Settings
        try rig.listen(on: .single(1))
        let played = try interface.play()

        // Assert: still on, input 2 alone, centered
        #expect(rig.isRunning, "still on")
        #expect(abs(played.left - 0.6) < 0.02, "left \(played.left)")
        #expect(
            abs(played.left - played.right) < 0.01, "left \(played.left), right \(played.right)")
        rig.stop()
    }

    /// The meter warns of clipping before the interface clips: one side
    /// near full scale shows, never hidden by a quieter other, as their
    /// average would, and whichever side it is, as a hard-panned echo
    /// may be loud on the right alone.
    @Test(arguments: [(Float(0.2), Float(0.6)), (0.6, 0.2)])
    func theMeterReadsThePairsLouderSide(input1: Float, input2: Float) async throws {
        // Arrange: the pedal's sides, one at 0.6 and the other at 0.2,
        // the pair chosen
        let interface = try TwoInputInterface(input1: input1, input2: input2)
        let rig = RigPlayer(engine: interface.engine)
        try rig.listen(on: .stereoPair)
        try rig.start()

        // Act: played, then a minute at most for the meter's tap, which
        // its own thread is handed: counted from here, as the test may
        // start long after the target's run did
        try interface.play()
        let limit = ContinuousClock.now + .seconds(60)
        while rig.inputLevel == 0, ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(10))
        }

        // Assert: the louder side's level
        #expect(abs(rig.inputLevel - 0.6) < 0.02, "level \(rig.inputLevel)")
        rig.stop()
    }

    @Test(arguments: [0, 1])
    func oneInputChosenBesideAPedalIsPlayedAloneCentered(input: Int) throws {
        // Arrange: the pedal's sides at 0.5 and 0.2, one input chosen,
        // the rig passing it through
        let interface = try TwoInputInterface(input1: 0.5, input2: 0.2)
        let rig = RigPlayer(engine: interface.engine)
        try rig.listen(on: .single(input))
        try rig.passThrough(true)
        try rig.start()

        // Act
        let played = try interface.play()

        // Assert: that input's level alone, centered, both sides alike
        let level: Float = input == 0 ? 0.5 : 0.2
        #expect(abs(played.left - level) < 0.02, "left \(played.left)")
        #expect(
            abs(played.left - played.right) < 0.01, "left \(played.left), right \(played.right)")
        rig.stop()
    }
}
