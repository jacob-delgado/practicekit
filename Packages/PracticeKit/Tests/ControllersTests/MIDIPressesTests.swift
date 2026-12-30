import Controllers
import Foundation
import PracticeVocabulary
import Testing

/// The presses in what a pedal or controller sends: a note, a program
/// change, or a controller's value reaching its middle while it is up.
struct MIDIPressesTests {
    private static let sustain = MIDITrigger(kind: .controlChange, channel: 1, number: 64)

    /// Each message of `messages` read in turn, 10 ms apart, the presses
    /// it made.
    private static func presses(in messages: [[UInt8]]) -> [MIDITrigger] {
        presses(in: messages.enumerated().map { (seconds: Double($0) * 0.01, bytes: $1) })
    }

    /// Each message of `messages` read in turn at its time, the presses it
    /// made.
    private static func presses(
        in messages: [(seconds: TimeInterval, bytes: [UInt8])]
    ) -> [MIDITrigger] {
        var reading = MIDIPresses()
        return messages.compactMap { reading.press(in: $0.bytes, from: 1, at: $0.seconds) }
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

    /// Some footswitches send only their "on" value, once a press, and
    /// nothing as they come up.
    @Test func aFootswitchSendingOnlyItsOnValueIsAPressEachTime() {
        // Arrange: 127 once, then again a second later
        let messages: [(seconds: TimeInterval, bytes: [UInt8])] = [
            (0, [0xB0, 64, 127]), (1, [0xB0, 64, 127]),
        ]

        // Act
        let presses = Self.presses(in: messages)

        // Assert
        #expect(presses == [Self.sustain, Self.sustain])
    }

    /// A pedal held down sends a value again only as it moves, so the
    /// same value sent again is a press only after a quarter of a second
    /// with nothing else from the controller.
    @Test(arguments: [(TimeInterval(0.1), 1), (0.25, 2)])
    func theSameValueAgainIsAPressOnlyAfterAPause(after gap: TimeInterval, presses expected: Int) {
        // Arrange
        let messages: [(seconds: TimeInterval, bytes: [UInt8])] = [
            (0, [0xB0, 64, 127]), (gap, [0xB0, 64, 127]),
        ]

        // Act
        let presses = Self.presses(in: messages)

        // Assert
        #expect(presses.count == expected)
    }

    @Test func aPedalHeldDownAndMovingIsOnePress() {
        // Arrange: held at its bottom, moving a little, within 50 ms
        let messages: [(seconds: TimeInterval, bytes: [UInt8])] = [
            (0, [0xB0, 64, 127]), (0.02, [0xB0, 64, 126]), (0.04, [0xB0, 64, 127]),
        ]

        // Act
        let presses = Self.presses(in: messages)

        // Assert
        #expect(presses == [Self.sustain])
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

    @Test func eachSourceGoesDownOnItsOwn() {
        // Arrange: a keyboard's half-damper (source 1) held part way, and
        // a footswitch (source 2) sending the same controller
        var reading = MIDIPresses()
        _ = reading.press(in: [0xB0, 64, 100], from: 1, at: 0)

        // Act: the footswitch pressed and let up, then the half-damper
        // moved, still held
        let presses = [
            reading.press(in: [0xB0, 64, 127], from: 2, at: 1),
            reading.press(in: [0xB0, 64, 0], from: 2, at: 1.1),
            reading.press(in: [0xB0, 64, 101], from: 1, at: 2),
        ]

        // Assert
        #expect(presses == [Self.sustain, nil, nil])
    }

    /// A pedal unplugged while down, or a wireless one that dropped out,
    /// sends no "up" before it is back.
    @Test func everyControllerIsUpOnceTheDevicesChange() {
        // Arrange: down, and the devices changed
        var reading = MIDIPresses()
        _ = reading.press(in: [0xB0, 64, 127], from: 1, at: 0)
        reading.releaseAll()

        // Act: down again, at once
        let press = reading.press(in: [0xB0, 64, 127], from: 1, at: 0.1)

        // Assert
        #expect(press == Self.sustain)
    }

    /// Reset All Controllers, which many devices send as they connect,
    /// puts every controller of its source's channel up.
    @Test(arguments: [(UInt8(0xB0), Optional(sustain)), (0xB1, nil)])
    func resetAllControllersPutsItsChannelsControllersUp(
        resetOn status: UInt8, then expected: MIDITrigger?
    ) {
        // Arrange: CC 64 down on channel 1, then a reset on `status`'s
        var reading = MIDIPresses()
        _ = reading.press(in: [0xB0, 64, 127], from: 1, at: 0)
        let reset = reading.press(in: [status, 121, 0], from: 1, at: 0.05)

        // Act: down again, at once
        let press = reading.press(in: [0xB0, 64, 127], from: 1, at: 0.1)

        // Assert
        #expect(reset == nil, "the reset no press")
        #expect(press == expected)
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
