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
            let copied = buffer.withChannel(channel) { samples, stride, frames in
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

/// Plays a reference pitch for a string: a plucked-string sound made with
/// the Karplus-Strong method, so no recorded audio is needed.
@MainActor
public final class ReferenceTone {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat?
    private let isSilent: Bool

    /// A tone player; `silent` renders nothing audible, for tests.
    /// Nothing is connected until the first sound.
    public init(silent: Bool = false) {
        isSilent = silent
        format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)
        engine.attach(player)
    }

    /// Plucks a string at `hertz` for two seconds.
    public func pluck(hertz: Double) {
        guard !isSilent, let format, let buffer = Self.pluck(hertz: hertz, format: format) else {
            return
        }
        sound(buffer, format: format)
    }

    /// Strums the strings at `hertz`, lowest first, a little apart, as a
    /// chord: for hearing a chord shape or a change.
    public func strum(hertz: [Double]) {
        guard !hertz.isEmpty else { return }
        play(Self.strum(hertz: hertz, sampleRate: rate))
    }

    /// The rate ``play(_:)`` expects its samples at.
    public var rate: Double { format?.sampleRate ?? 48_000 }

    /// Plays `samples`, rendered at ``rate``, once, in place of whatever
    /// was playing: a scale over a drone, say.
    public func play(_ samples: [Float]) {
        guard !isSilent, let format, let buffer = Self.buffer(samples, format: format) else {
            return
        }
        sound(buffer, format: format)
    }

    /// Stops whatever is playing: a pluck, a strum, or samples such as a
    /// scale over a drone.
    public func stop() {
        player.stop()
    }

    /// Plays `buffer` in place of whatever was playing.
    private func sound(_ buffer: AVAudioPCMBuffer, format: AVAudioFormat) {
        do {
            try startPlaying(buffer, format: format)
        } catch {
            // Carrying on unheard: the engine refuses the player, or can't
            // start or play, only with no sound device, or with the device
            // gone between the start and the play. No state depends on the
            // tone, but the tuner's reference, a lesson's note, a Quiz ear
            // question or the chord step goes silent, and nothing says so
            // yet (#580); the next sound starts the engine again.
            player.stop()
        }
    }

    /// Starts the engine if it isn't running, connecting the player to it
    /// the first time, and plays `buffer` in place of whatever was playing.
    private func startPlaying(_ buffer: AVAudioPCMBuffer, format: AVAudioFormat) throws {
        if !engine.isRunning {
            try engine.connectToMainMixerIfUnconnected(player, format: format)
            try engine.start()
        }
        player.stop()
        player.scheduleBuffer(buffer)
        try player.playAudio()
    }

    /// The samples of a strum: each string plucked `spread` seconds after the
    /// one before, mixed and kept within -1 to 1.
    public nonisolated static func strum(
        hertz: [Double], sampleRate: Double, spread: Double = 0.025, seconds: Double = 2
    ) -> [Float] {
        let offset = Int(sampleRate * spread)
        var mix = [Float](repeating: 0, count: Int(sampleRate * seconds) + offset * hertz.count)
        for (index, pitch) in hertz.enumerated() {
            for (frame, sample) in pluck(hertz: pitch, sampleRate: sampleRate, seconds: seconds)
                .enumerated()
            {
                mix[index * offset + frame] += sample
            }
        }
        let peak = mix.map(abs).max() ?? 0
        return peak > 0.9 ? mix.map { $0 * 0.9 / peak } : mix
    }

    private static func pluck(hertz: Double, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        buffer(pluck(hertz: hertz, sampleRate: format.sampleRate, seconds: 2), format: format)
    }

    private nonisolated static func pluck(
        hertz: Double, sampleRate: Double, seconds: Double
    ) -> [Float] {
        let frames = Int(sampleRate * seconds)
        let period = max(2, Int((sampleRate / hertz).rounded()))
        var ring = (0..<period).map { _ in Float.random(in: -0.5...0.5) }
        var samples = [Float](repeating: 0, count: frames)
        for frame in 0..<frames {
            let index = frame % period
            let next = ring[(index + 1) % period]
            let sample = ring[index]
            samples[frame] = sample
            ring[index] = 0.996 * 0.5 * (sample + next)
        }
        return samples
    }

    private static func buffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
            let data = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (frame, sample) in samples.enumerated() { data[frame] = sample }
        return buffer
    }
}
