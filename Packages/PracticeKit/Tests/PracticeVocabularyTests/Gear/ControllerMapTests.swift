import Foundation
import PracticeVocabulary
import Testing

struct ControllerMapTests {
    @Test func aFootswitchGoingDownIsAPressAndComingUpIsNot() {
        // Act & Assert: CC 64 on channel 1, down (127) then up (0)
        #expect(
            MIDITrigger.press(in: [0xB0, 64, 127])
                == MIDITrigger(kind: .controlChange, channel: 1, number: 64))
        #expect(MIDITrigger.press(in: [0xB0, 64, 0]) == nil)
    }

    @Test func notesAndProgramChangesArePresses() {
        // Act & Assert
        #expect(
            MIDITrigger.press(in: [0x92, 60, 100])
                == MIDITrigger(kind: .note, channel: 3, number: 60))
        #expect(
            MIDITrigger.press(in: [0x92, 60, 0]) == nil, "a note on at velocity 0 is a release")
        #expect(
            MIDITrigger.press(in: [0xC0, 4])
                == MIDITrigger(kind: .programChange, channel: 1, number: 4))
    }

    @Test func otherMessagesAreNotPresses() {
        // Act & Assert: clock, pitch bend, a lone data byte
        #expect(MIDITrigger.press(in: [0xF8]) == nil)
        #expect(MIDITrigger.press(in: [0xE0, 0, 64]) == nil)
        #expect(MIDITrigger.press(in: [64]) == nil)
    }

    @Test func eachActionAnswersToOneTrigger() {
        // Arrange
        var map = ControllerMap()
        let first = MIDITrigger(kind: .controlChange, channel: 1, number: 64)
        let second = MIDITrigger(kind: .controlChange, channel: 1, number: 65)

        // Act: play/pause moves from the first pedal to the second
        map.map(first, to: .playPause)
        map.map(second, to: .playPause)

        // Assert
        #expect(map.action(for: first) == nil)
        #expect(map.action(for: second) == .playPause)
        #expect(map.trigger(for: .playPause) == second)
    }

    @Test(arguments: [
        (MIDITrigger(kind: .note, channel: 10, number: 36), "Note 36, channel 10"),
        (MIDITrigger(kind: .controlChange, channel: 1, number: 64), "CC 64, channel 1"),
        (MIDITrigger(kind: .programChange, channel: 1, number: 0), "Program 1, channel 1"),
    ])
    func aMIDIPressReadsAsItsKindAndChannel(trigger: MIDITrigger, name: String) {
        // Act & Assert
        #expect(trigger.name == name)
    }
}

struct KeyTriggerTests {
    private static let pageDown = KeyTrigger(keyCode: 121)

    @Test func aPageTurnersKeyCanDoAnAction() {
        // Arrange
        var map = ControllerMap()

        // Act
        map.map(Self.pageDown, to: .nextStep)

        // Assert
        #expect(map.action(for: Self.pageDown) == .nextStep)
        #expect(map.key(for: .nextStep) == Self.pageDown)
    }

    @Test func anActionAnswersToAKeyOrAMIDIPressNotBoth() {
        // Arrange
        var map = ControllerMap()
        let footswitch = MIDITrigger(kind: .controlChange, channel: 1, number: 64)
        map.map(footswitch, to: .playPause)

        // Act: the key takes play/pause from the footswitch, then back
        map.map(Self.pageDown, to: .playPause)
        let byKey =
            map.action(for: footswitch) == nil && map.action(for: Self.pageDown) == .playPause
        map.map(footswitch, to: .playPause)

        // Assert
        #expect(byKey)
        #expect(map.action(for: Self.pageDown) == nil)
        #expect(map.key(for: .playPause) == nil)
        #expect(map.trigger(for: .playPause) == footswitch)
    }
}

struct ControlActionTests {
    @Test func rigActionsNameTheirSlotsAToD() {
        // Act
        let slots = [ControlAction.rigA, .rigB, .rigC, .rigD].map(\.rigSlot)

        // Assert: slots 0 to 3; other actions choose no rig
        #expect(slots == [0, 1, 2, 3])
        #expect(ControlAction.nextRig.rigSlot == nil)
        #expect(ControlAction.playPause.rigSlot == nil)
    }

    @Test func everyActionHasItsOwnTitle() {
        // Act
        let titles = ControlAction.allCases.map(\.title)

        // Assert
        #expect(Set(titles).count == titles.count)
    }
}
