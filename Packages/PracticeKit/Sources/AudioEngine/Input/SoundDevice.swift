import CoreAudio

/// A sound device as Core Audio describes it, read when asked. Core Audio
/// is what tells of the Mac's default input changing
/// (``DefaultInputObserver``), so a device read as it tells reads as the
/// one just plugged in, not as AVFoundation's list of capture devices,
/// which follows in its own time. Reading one asks no permission.
package struct SoundDevice {
    private let id: AudioObjectID

    /// The Mac's default input, chosen in System Settings; nil with none.
    static var defaultInput: SoundDevice? {
        systemDevice(kAudioHardwarePropertyDefaultInputDevice)
    }

    /// The Mac's default output, chosen in System Settings; nil with none.
    static var defaultOutput: SoundDevice? {
        systemDevice(kAudioHardwarePropertyDefaultOutputDevice)
    }

    /// Its name ("Scarlett 2i2 USB", "MacBook Pro Microphone"); nil when
    /// Core Audio won't say.
    var name: String? {
        let name = read(kAudioObjectPropertyName, as: Unmanaged<CFString>?.none)
        return name?.map { $0.takeRetainedValue() as String }
    }

    /// How it connects: `kAudioDeviceTransportTypeBuiltIn`, USB,
    /// Bluetooth…; nil when Core Audio won't say.
    var transport: UInt32? {
        read(kAudioDevicePropertyTransportType, as: UInt32(0))
    }

    /// What its output plays out of: 'hdpn', headphones in the Mac's own
    /// jack, or 'ispk', its speakers; nil for a device that doesn't say.
    var outputSource: UInt32? {
        read(kAudioDevicePropertyDataSource, as: UInt32(0), scope: kAudioObjectPropertyScopeOutput)
    }

    /// How many inputs it has: 1 for most microphones, 2 for a two-input
    /// interface; nil when Core Audio won't say.
    var inputCount: Int? {
        var address = Self.address(
            kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0
        else { return nil }
        // A device with no input streams answers a list shorter than one
        // `AudioBufferList`; bound as one below, the memory must hold it.
        let streams = UnsafeMutableRawPointer.allocate(
            byteCount: max(Int(size), MemoryLayout<AudioBufferList>.size),
            alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { streams.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, streams) == noErr
        else { return nil }
        return Self.inputCount(
            of: UnsafeMutableAudioBufferListPointer(
                streams.bindMemory(to: AudioBufferList.self, capacity: 1)))
    }

    /// How many inputs a device has whose input streams are `streams`:
    /// their channels together, as an interface may give each input a
    /// stream of its own.
    package static func inputCount(of streams: some Sequence<AudioBuffer>) -> Int {
        streams.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    /// The system's device `selector` names; nil with none.
    private static func systemDevice(_ selector: AudioObjectPropertySelector) -> SoundDevice? {
        let system = SoundDevice(id: AudioObjectID(kAudioObjectSystemObject))
        guard let id = system.read(selector, as: AudioObjectID(kAudioObjectUnknown)),
            id != kAudioObjectUnknown
        else { return nil }
        return SoundDevice(id: id)
    }

    /// Its property `selector`, a `T` such as `initial`; nil when Core
    /// Audio won't say.
    private func read<T: BitwiseCopyable>(
        _ selector: AudioObjectPropertySelector, as initial: T,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> T? {
        var address = Self.address(selector, scope: scope)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }

    private static func address(
        _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
