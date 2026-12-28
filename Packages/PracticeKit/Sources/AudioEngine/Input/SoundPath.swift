@preconcurrency import AVFoundation
import CoreAudio

/// Whether what the app plays reaches the input chosen in System
/// Settings: the Mac's own microphone hears its speakers, or a display's
/// or a desk's, but not headphones; an interface's input, where a guitar
/// is plugged in, hears the guitar alone.
public enum SoundPath {
    /// Whether the input hears what the app plays: the Mac's microphone,
    /// the sound out of anything but headphones. Reading it asks no
    /// permission.
    public static var inputHearsThePlaying: Bool {
        inputIsBuiltIn && !outputIsHeadphones
    }

    /// Whether the input chosen is the Mac's own microphone.
    public static var inputIsBuiltIn: Bool {
        AVCaptureDevice.default(for: .audio)?.transportType
            == Int32(kAudioDeviceTransportTypeBuiltIn)
    }

    /// Whether the sound comes out of headphones: the Mac's own jack with
    /// headphones in it, or Bluetooth, most often AirPods, as Core Audio
    /// doesn't tell a Bluetooth speaker from them. Anything Core Audio
    /// won't say is taken for speakers.
    static var outputIsHeadphones: Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard
            let output = read(
                kAudioHardwarePropertyDefaultOutputDevice, of: system, as: AudioObjectID(0)),
            let transport = read(kAudioDevicePropertyTransportType, of: output, as: UInt32(0))
        else { return false }
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return true
        case kAudioDeviceTransportTypeBuiltIn:
            return read(
                kAudioDevicePropertyDataSource, of: output, as: UInt32(0),
                scope: kAudioObjectPropertyScopeOutput) == headphonesSource
        default:
            return false
        }
    }

    /// The built-in output's source with headphones in its jack, 'hdpn'.
    private static let headphonesSource: UInt32 = 0x6864_706E

    /// `object`'s property `selector`, a `T` such as `initial`; nil when
    /// Core Audio won't say.
    private static func read<T: BitwiseCopyable>(
        _ selector: AudioObjectPropertySelector, of object: AudioObjectID, as initial: T,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> T? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }
}
