@preconcurrency import AVFoundation

/// Something that hears the guitar: blocks of mono samples and their rate.
/// The microphone or audio interface in the app; a synthesized string in
/// tests.
@MainActor
public protocol SampleSource: AnyObject {
    /// Starts delivering blocks to `receive`, on a thread of the source's
    /// choosing, and calls `deviceChanged` on the main actor each time its
    /// device changes under it (an audio interface plugged in or out),
    /// having stopped delivering: until the next start, a stop or a
    /// failed start too, so a device plugged in where there was none is
    /// heard of. Call it once until
    /// ``stop()``: a second start would tap the input over its tap, which
    /// it refuses. A start that throws may have begun, as a tap installed
    /// before its engine refused to start: stop it too.
    func start(
        receive: @escaping @Sendable ([Float], Double) -> Void,
        deviceChanged: @escaping @MainActor @Sendable () -> Void
    ) throws
    /// Stops delivering.
    func stop()
}

/// The Mac's selected input (a microphone or audio interface), as mono
/// blocks. Asking for it the first time shows the system's microphone
/// permission prompt.
@MainActor
public final class LiveInput: SampleSource {
    /// Why the input could not be heard.
    public enum Failure: Error, Equatable {
        /// Nothing can be heard: the input has no channels, nothing being
        /// connected, or the engine refused its tap or couldn't start.
        case noInput
    }

    private let engine: AVAudioEngine
    private var devices: DeviceChangeObserver?
    /// The Mac's default input changing, heard while the engine isn't
    /// running: a start that found no input left it stopped.
    private var defaultInput: DefaultInputObserver?
    /// Told as the device changes, from a start until the next.
    private var deviceChanged: (@MainActor @Sendable () -> Void)?
    /// The input's channel the guitar comes in on, 0 for input 1, read
    /// at each start.
    private let channel: @MainActor () -> Int

    /// The system's selected input, heard on the channel `channel` gives
    /// as each start reads it (0 for input 1, as Settings chose).
    public convenience init(channel: @escaping @MainActor () -> Int) {
        self.init(engine: AVAudioEngine(), channel: channel)
    }

    /// The input of `engine`, heard on `channel`: for tests, an engine in
    /// manual rendering mode, which opens no device.
    package init(engine: AVAudioEngine, channel: @escaping @MainActor () -> Int) {
        self.engine = engine
        self.channel = channel
        devices = DeviceChangeObserver(engine: engine) { [weak self] in
            self?.deviceChanged?()
        }
        do {
            defaultInput = try DefaultInputObserver { [weak self] in self?.defaultInputChanged() }
        } catch {
            // Carrying on: an input plugged in after a start found none
            // is then heard only as a screen opens again.
            defaultInput = nil
        }
    }

    /// The Mac's default input changed: told as the device changing,
    /// unless the engine runs, whose own change tells it.
    private func defaultInputChanged() {
        guard !engine.isRunning else { return }
        deviceChanged?()
    }

    /// The name of the sound input chosen in System Settings ("Scarlett
    /// 2i2 USB", "MacBook Pro Microphone"); nil with none. Reading it asks
    /// no permission.
    public static var chosenName: String? {
        AVCaptureDevice.default(for: .audio)?.localizedName
    }

    /// How many inputs the sound input chosen in System Settings has: 1
    /// for most microphones, 2 for a two-input interface; nil with none.
    /// Reading it asks no permission.
    public static var chosenInputCount: Int? {
        guard let device = AVCaptureDevice.default(for: .audio),
            let format = CMAudioFormatDescriptionGetStreamBasicDescription(
                device.activeFormat.formatDescription)
        else { return nil }
        return Int(format.pointee.mChannelsPerFrame)
    }

    /// Starts hearing the input; blocks arrive on the tap's thread, off
    /// the real-time threads, and `deviceChanged` hears, on the main
    /// actor, of each change of the device under it until the next start,
    /// the engine stopped by then, the tap at the format from before: stop
    /// and start it again to hear the device there is now. Call it once
    /// until ``stop()``: a second start would tap the input over its tap,
    /// which the input refuses. Throws ``Failure/noInput`` when nothing
    /// can be heard; one that throws as its engine won't start has tapped
    /// the input: stop it, which takes the tap off.
    public func start(
        receive: @escaping @Sendable ([Float], Double) -> Void,
        deviceChanged: @escaping @MainActor @Sendable () -> Void
    ) throws {
        // Kept before anything can fail: with no input to hear, one
        // plugged in is told too.
        self.deviceChanged = deviceChanged
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else { throw Failure.noInput }
        let rate = format.sampleRate
        do {
            try input.installAudioTap(
                onBus: 0, bufferSize: 2_048, format: format,
                tapProvider: Self.tap(rate: rate, channel: channel(), receive: receive))
            try engine.start()
        } catch {
            throw Failure.noInput
        }
    }

    /// The tap, made outside the main actor, as every block the system
    /// calls on a thread of its own is. AVFoundation calls it on the tap's
    /// thread, off the real-time threads (AudioEngine/CLAUDE.md, *Which
    /// code runs where*), so copying `channel` out is allowed.
    private nonisolated static func tap(
        rate: Double, channel: Int, receive: @escaping @Sendable ([Float], Double) -> Void
    ) -> AudioTap {
        { buffer, _ in
            let copied = buffer.withChannel(InputChannel(channel)) { samples, stride, frames in
                (0..<frames).map { samples[$0 * stride] }
            }
            guard let copied else { return }
            receive(copied, rate)
        }
    }

    /// Stops hearing the input.
    public func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }
}
