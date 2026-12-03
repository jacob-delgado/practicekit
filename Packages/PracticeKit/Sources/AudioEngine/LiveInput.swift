@preconcurrency import AVFoundation

/// Something that hears the guitar: blocks of mono samples and their rate.
/// The microphone or audio interface in the app; a synthesized string in
/// tests.
@MainActor
public protocol SampleSource: AnyObject {
    /// Starts delivering blocks to `receive`, on a thread of the source's
    /// choosing.
    func start(receive: @escaping @Sendable ([Float], Double) -> Void) throws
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
        /// The input has no channels: nothing is connected.
        case noInput
    }

    private let engine = AVAudioEngine()

    /// The system's selected input.
    public init() {}

    /// Starts hearing the input; blocks arrive on the input's own thread.
    public func start(receive: @escaping @Sendable ([Float], Double) -> Void) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else { throw Failure.noInput }
        let rate = format.sampleRate
        input.installTap(
            onBus: 0, bufferSize: 2_048, format: format,
            block: Self.tap(rate: rate, receive: receive))
        try engine.start()
    }

    /// The tap block, made outside the main actor: the input calls it on
    /// its own thread, and a closure formed in a main-actor method would be
    /// isolated to the main actor and trap there. That thread is not the
    /// render thread, so copying the block out is allowed.
    private nonisolated static func tap(
        rate: Double, receive: @escaping @Sendable ([Float], Double) -> Void
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let data = buffer.floatChannelData else { return }
            receive(
                Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength))), rate)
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
    public init(silent: Bool = false) {
        isSilent = silent
        format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)
        engine.attach(player)
        if let format { engine.connect(player, to: engine.mainMixerNode, format: format) }
    }

    /// Plucks a string at `hertz` for two seconds.
    public func pluck(hertz: Double) {
        guard !isSilent, let format, let buffer = Self.pluck(hertz: hertz, format: format) else {
            return
        }
        // With no sound device the engine cannot start; the tone is simply not
        // heard, and nothing else depends on it.
        if !engine.isRunning { try? engine.start() }
        player.stop()
        player.scheduleBuffer(buffer)
        player.play()
    }

    private static func pluck(hertz: Double, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(format.sampleRate * 2)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
            let data = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = frames
        let period = max(2, Int((format.sampleRate / hertz).rounded()))
        var ring = (0..<period).map { _ in Float.random(in: -0.5...0.5) }
        for frame in 0..<Int(frames) {
            let index = frame % period
            let next = ring[(index + 1) % period]
            let sample = ring[index]
            data[frame] = sample
            ring[index] = 0.996 * 0.5 * (sample + next)
        }
        return buffer
    }
}
