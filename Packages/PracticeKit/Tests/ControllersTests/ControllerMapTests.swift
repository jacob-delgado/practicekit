import Controllers
import Foundation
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

    @Test func aMapSurvivesBeingSaved() throws {
        // Arrange
        var map = ControllerMap()
        map.map(MIDITrigger(kind: .note, channel: 10, number: 36), to: .clean)
        map.map(MIDITrigger(kind: .programChange, channel: 1, number: 0), to: .nextStep)

        // Act
        let saved = try JSONDecoder().decode(ControllerMap.self, from: JSONEncoder().encode(map))

        // Assert
        #expect(saved == map)
        #expect(
            MIDITrigger(kind: .programChange, channel: 1, number: 0).name == "Program 1, channel 1")
    }
}

struct KeyTriggerTests {
    private static let pageDown = KeyTrigger(keyCode: 121, name: "Page Down")

    @Test func aPageTurnersKeyCanDoAnAction() {
        // Arrange
        var map = ControllerMap()

        // Act
        map.map(Self.pageDown, to: .nextStep)

        // Assert
        #expect(map.action(for: Self.pageDown) == .nextStep)
        #expect(map.assignment(for: .nextStep) == "Page Down")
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
        #expect(map.assignment(for: .playPause) == "CC 64, channel 1")
    }

    @Test func aKeyIsTheSameKeyWhateverItWasCalled() {
        // Act & Assert: a key is its key code
        #expect(
            KeyTrigger(keyCode: 121, name: "Page Down") == KeyTrigger(keyCode: 121, name: "PgDn"))
    }

    @Test func keysSurviveBeingSavedAndOldMapsStillRead() throws {
        // Arrange
        var map = ControllerMap()
        map.map(Self.pageDown, to: .nextStep)
        let old = Data(#"{"actions":[]}"#.utf8)

        // Act
        let saved = try JSONDecoder().decode(ControllerMap.self, from: JSONEncoder().encode(map))
        let fromBefore = try JSONDecoder().decode(ControllerMap.self, from: old)

        // Assert
        #expect(saved.assignment(for: .nextStep) == "Page Down")
        #expect(fromBefore == ControllerMap())
    }
}

struct DeviceStatusTests {
    private static let now = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aDeviceThatHasSentNothingSaysSo() {
        // Act & Assert: the Dual Stomp Lite case
        #expect(DeviceStatus.text(lastPress: nil, now: Self.now) == "nothing received yet")
    }

    @Test func aDeviceSaysWhenItWasLastPressed() {
        // Act & Assert
        #expect(DeviceStatus.text(lastPress: Self.now - 5, now: Self.now) == "pressed just now")
        #expect(
            DeviceStatus.text(lastPress: Self.now - 150, now: Self.now) == "last pressed 2 min ago")
    }
}

struct UniversalPacketTests {
    @Test func aMIDIOnePacketGivesItsBytes() {
        // Act & Assert: type 2, group 0, CC 64 on channel 1 at 127
        #expect(MIDIListener.bytes(ofUniversalPacket: [0x20B0_407F]) == [0xB0, 64, 127])
        #expect(MIDIListener.bytes(ofUniversalPacket: [0x20C0_0500]) == [0xC0, 5])
    }

    @Test func otherPacketsHaveNoBytes() {
        // Act & Assert: a utility message and a MIDI 2.0 channel voice message
        #expect(MIDIListener.bytes(ofUniversalPacket: [0x0000_0000]) == nil)
        #expect(MIDIListener.bytes(ofUniversalPacket: [0x4090_3C00, 0xFFFF_0000]) == nil)
        #expect(MIDIListener.bytes(ofUniversalPacket: []) == nil)
    }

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
