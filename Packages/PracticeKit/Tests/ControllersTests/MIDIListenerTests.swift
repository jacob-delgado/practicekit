import Controllers
import Foundation
import Testing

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
}
