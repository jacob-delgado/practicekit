import CoreAudio

/// Whether what the app plays reaches the input chosen in System
/// Settings: the Mac's own microphone hears its speakers, or a display's
/// or a desk's, but not headphones; an interface's input, where a guitar
/// is plugged in, hears the guitar alone.
public enum SoundPath {
    /// Whether the input hears what the app plays: the Mac's microphone,
    /// the sound out of anything but headphones. Reading it asks no
    /// permission.
    public static var inputHearsTheOutput: Bool {
        let output = SoundDevice.defaultOutput
        return inputHearsTheOutput(
            inputTransport: SoundDevice.defaultInput?.transport,
            outputTransport: output?.transport, outputSource: output?.outputSource)
    }

    /// Whether the input chosen is the Mac's own microphone.
    static var inputIsBuiltIn: Bool {
        SoundDevice.defaultInput?.transport == kAudioDeviceTransportTypeBuiltIn
    }

    /// Whether an input connected by `inputTransport` hears an output
    /// connected by `outputTransport`, playing out of `outputSource`: the
    /// Mac's own microphone does, but for headphones. A USB microphone, or
    /// a display's or a webcam's, hears speakers too, but Core Audio tells
    /// it from an interface's input only by its connection, which they
    /// share, so it is taken for one.
    package static func inputHearsTheOutput(
        inputTransport: UInt32?, outputTransport: UInt32?, outputSource: UInt32?
    ) -> Bool {
        inputTransport == kAudioDeviceTransportTypeBuiltIn
            && !isHeadphones(transport: outputTransport, source: outputSource)
    }

    /// Whether an output connected by `transport`, playing out of
    /// `source`, is headphones: the Mac's own jack with headphones in it,
    /// or Bluetooth, most often AirPods, as Core Audio doesn't tell a
    /// Bluetooth speaker from them. Anything Core Audio won't say, and
    /// headphones on a USB, display or dock output, which it describes
    /// as their connection alone, are taken for speakers.
    package static func isHeadphones(transport: UInt32?, source: UInt32?) -> Bool {
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            true
        case kAudioDeviceTransportTypeBuiltIn:
            source == headphonesSource
        default:
            false
        }
    }

    /// The built-in output's source with headphones in its jack, 'hdpn'.
    private static let headphonesSource: UInt32 = 0x6864_706E
}
