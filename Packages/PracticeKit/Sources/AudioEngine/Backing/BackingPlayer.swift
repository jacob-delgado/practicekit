import AVFoundation

/// Plays something to play along with (a drone, a drum groove) as a loop.
/// The loop is scheduled once with `.loops`, so the player node repeats it
/// sample for sample: a one-bar groove keeps exact time however long it
/// plays.
@MainActor
public final class BackingPlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let sampleRate: Double
    private let isSilent: Bool

    /// Why playing failed.
    public enum Failure: Error {
        case noOutput
    }

    /// A player; `silent` plays nothing, for tests.
    public init(sampleRate: Double = 48_000, silent: Bool = false) {
        self.sampleRate = sampleRate
        isSilent = silent
        engine.attach(node)
        if let format = Self.format(sampleRate) {
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
    }

    /// The rate to render loops at.
    public var rate: Double { sampleRate }

    /// How loud, 0 to 1.
    public var volume: Float {
        get { node.volume }
        set { node.volume = newValue }
    }

    /// Whether a loop is playing.
    public private(set) var isPlaying = false

    /// Replaces whatever was playing with `samples` (rendered at ``rate``),
    /// looped.
    public func loop(_ samples: [Float]) throws {
        guard !isSilent else {
            isPlaying = true
            return
        }
        guard let format = Self.format(sampleRate),
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
            let channel = buffer.floatChannelData?[0]
        else { throw Failure.noOutput }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            channel.update(from: base, count: samples.count)
        }
        if !engine.isRunning {
            do { try engine.start() } catch { throw Failure.noOutput }
        }
        node.stop()
        node.scheduleBuffer(buffer, at: nil, options: .loops)
        node.play()
        isPlaying = true
    }

    /// Stops the loop.
    public func stop() {
        guard isPlaying else { return }
        isPlaying = false
        guard !isSilent else { return }
        node.stop()
        engine.stop()
    }

    private static func format(_ rate: Double) -> AVAudioFormat? {
        AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
    }
}
