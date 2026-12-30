import Controllers
import PracticeVocabulary
import Testing

/// The presses in what a pedal or controller sends: a note, a program
/// change, or a controller's value reaching its middle while it is up.
struct MIDIPressesTests {
    private static let sustain = MIDITrigger(kind: .controlChange, channel: 1, number: 64)

    /// Each message of `messages` read in turn, the presses it made.
    private static func presses(in messages: [[UInt8]]) -> [MIDITrigger] {
        var reading = MIDIPresses()
        return messages.compactMap { reading.press(in: $0) }
    }

    @Test func aPedalSweptDownAndUpIsOnePress() {
        // Arrange: an expression or half-damper pedal on CC 64, swept
        // through its travel and back
        let sweep = Array(stride(from: 0, through: 127, by: 8)) + [127]
        let messages = (sweep + sweep.reversed()).map { [0xB0, 64, UInt8($0)] }

        // Act
        let presses = Self.presses(in: messages)

        // Assert
        #expect(presses == [Self.sustain])
    }

    /// A momentary footswitch's two messages a press. A latching one
    /// sends one of them a press, so works on every other: Settings says
    /// to set it to momentary.
    @Test func aFootswitchDownThenUpIsOnePress() {
        // Arrange: down and up again, twice
        let messages: [[UInt8]] = [
            [0xB0, 64, 127], [0xB0, 64, 0], [0xB0, 64, 127], [0xB0, 64, 0],
        ]

        // Act
        let presses = Self.presses(in: messages)

        // Assert
        #expect(presses == [Self.sustain, Self.sustain])
    }

    @Test func aValueStillAtOrAboveTheMiddleIsNoNewPress() {
        // Arrange: down, then held down at the middle and above
        let messages: [[UInt8]] = [[0xB0, 64, 100], [0xB0, 64, 64], [0xB0, 64, 127]]

        // Act
        let presses = Self.presses(in: messages)

        // Assert
        #expect(presses == [Self.sustain])
    }

    @Test func aPedalRestingNearTheMiddleIsOnePress() {
        // Arrange: a half-damper rested about its middle, its value
        // wavering across 64
        let messages = [70, 63, 64, 62, 65].map { [0xB0, 64, UInt8($0)] }

        // Act
        let presses = Self.presses(in: messages)

        // Assert
        #expect(presses == [Self.sustain])
    }

    /// The switch comes up only at 40 or below.
    @Test(arguments: [(UInt8(30), 2), (40, 2), (41, 1)])
    func aPressComesUpOnlyFarBelowTheMiddle(fallingTo low: UInt8, presses expected: Int) {
        // Arrange: down, back to `low`, down again
        let messages: [[UInt8]] = [[0xB0, 64, 127], [0xB0, 64, low], [0xB0, 64, 127]]

        // Act
        let presses = Self.presses(in: messages)

        // Assert
        #expect(presses.count == expected)
    }

    @Test func eachControllerOnEachChannelGoesDownOnItsOwn() {
        // Arrange: CC 64 on channel 1, CC 65 on channel 1 and CC 64 on
        // channel 2 each go down while the others are down
        let messages: [[UInt8]] = [[0xB0, 64, 127], [0xB0, 65, 127], [0xB1, 64, 127]]

        // Act
        let presses = Self.presses(in: messages)

        // Assert
        #expect(
            presses == [
                Self.sustain,
                MIDITrigger(kind: .controlChange, channel: 1, number: 65),
                MIDITrigger(kind: .controlChange, channel: 2, number: 64),
            ])
    }

    @Test func notesAndProgramChangesArePresses() {
        // Act & Assert
        #expect(
            Self.presses(in: [[0x92, 60, 100]]) == [
                MIDITrigger(kind: .note, channel: 3, number: 60)
            ])
        #expect(
            Self.presses(in: [[0x92, 60, 0]]).isEmpty, "a note on at velocity 0 is a release")
        #expect(
            Self.presses(in: [[0xC0, 4]])
                == [MIDITrigger(kind: .programChange, channel: 1, number: 4)])
    }

    @Test func otherMessagesAreNotPresses() {
        // Act & Assert: clock, pitch bend, a lone data byte
        #expect(Self.presses(in: [[0xF8], [0xE0, 0, 64], [64]]).isEmpty)
    }
}
