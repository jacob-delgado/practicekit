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
        inputIsBuiltIn && !outputIsHeadphones
    }

    /// Whether the input chosen is the Mac's own microphone.
    static var inputIsBuiltIn: Bool {
        SoundDevice.defaultInput?.transport == kAudioDeviceTransportTypeBuiltIn
    }

    /// Whether the sound comes out of headphones: the Mac's own jack with
    /// headphones in it, or Bluetooth, most often AirPods, as Core Audio
    /// doesn't tell a Bluetooth speaker from them. Anything Core Audio
    /// won't say is taken for speakers.
    static var outputIsHeadphones: Bool {
        guard let output = SoundDevice.defaultOutput, let transport = output.transport
        else { return false }
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return true
        case kAudioDeviceTransportTypeBuiltIn:
            return output.outputSource == headphonesSource
        default:
            return false
        }
    }

    /// The built-in output's source with headphones in its jack, 'hdpn'.
    private static let headphonesSource: UInt32 = 0x6864_706E
}
