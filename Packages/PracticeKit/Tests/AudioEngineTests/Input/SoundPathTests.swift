import AudioEngine
import CoreAudio
import Testing

/// Whether what the app plays reaches the input decides when the tuner
/// takes what it hears for its own reference: a wrong four-character
/// code, a Bluetooth case dropped or the rule's two halves joined
/// wrongly would drop the guitar's readings, or let the reference read
/// as the guitar in tune, and no other test would see it. The devices
/// are as this Mac's Core Audio reports them.
struct SoundPathTests {
    @Test(arguments: [
        (kAudioDeviceTransportTypeBuiltIn, code("hdpn"), true),
        (kAudioDeviceTransportTypeBuiltIn, code("ispk"), false),
        (kAudioDeviceTransportTypeBuiltIn, nil, false),
        (kAudioDeviceTransportTypeBluetooth, nil, true),
        (kAudioDeviceTransportTypeBluetoothLE, nil, true),
        (kAudioDeviceTransportTypeUSB, nil, false),
        (kAudioDeviceTransportTypeDisplayPort, nil, false),
        (kAudioDeviceTransportTypeAirPlay, nil, false),
    ])
    func headphonesAreTheMacsJackWithThemInOrBluetooth(
        transport: UInt32, source: UInt32?, headphones: Bool
    ) {
        // Act
        let read = SoundPath.isHeadphones(transport: transport, source: source)

        // Assert
        #expect(read == headphones)
    }

    @Test func anOutputCoreAudioWontDescribeIsTakenForSpeakers() {
        // Act
        let read = SoundPath.isHeadphones(transport: nil, source: code("hdpn"))

        // Assert
        #expect(!read)
    }

    @Test(arguments: [
        (kAudioDeviceTransportTypeBuiltIn, kAudioDeviceTransportTypeBuiltIn, code("ispk"), true),
        (kAudioDeviceTransportTypeBuiltIn, kAudioDeviceTransportTypeBuiltIn, code("hdpn"), false),
        (kAudioDeviceTransportTypeBuiltIn, kAudioDeviceTransportTypeBluetooth, nil, false),
        (kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeBuiltIn, code("ispk"), false),
    ])
    func onlyTheMacsMicrophoneWithoutHeadphonesHearsTheOutput(
        input: UInt32, output: UInt32, source: UInt32?, hears: Bool
    ) {
        // Act
        let read = SoundPath.inputHearsTheOutput(
            inputTransport: input, outputTransport: output, outputSource: source)

        // Assert
        #expect(read == hears)
    }
}

/// Core Audio's four-character code for `name`, as 'hdpn'.
private func code(_ name: String) -> UInt32 {
    name.utf8.reduce(0) { $0 << 8 | UInt32($1) }
}
