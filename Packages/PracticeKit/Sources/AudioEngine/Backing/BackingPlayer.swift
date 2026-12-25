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
    /// The length of the loop playing, in frames.
    private var loopFrames = 0
    /// When a silent player started its loop, to say where it would be.
    private var silentStart: ContinuousClock.Instant?

    /// Why playing failed.
    public enum Failure: Error {
        case noOutput
    }

    /// A player; `silent` plays nothing, for tests. Nothing is connected
    /// until the first loop, which says if the engine refuses.
    public init(sampleRate: Double = 48_000, silent: Bool = false) {
        self.sampleRate = sampleRate
        isSilent = silent
        engine.attach(node)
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

    /// How far into the loop it is, in frames at ``rate``, while one
    /// plays; a silent player says where it would be.
    public var framesIntoLoop: Int? {
        guard isPlaying, loopFrames > 0 else { return nil }
        if let silentStart {
            let elapsed = (ContinuousClock.now - silentStart) / .seconds(1)
            return Int(elapsed * sampleRate) % loopFrames
        }
        guard let renderTime = node.lastRenderTime,
            let playerTime = node.playerTime(forNodeTime: renderTime)
        else { return nil }
        return Int(max(playerTime.sampleTime, 0)) % loopFrames
    }

    /// Replaces whatever was playing with `samples` (rendered at ``rate``),
    /// looped. Throws, playing nothing, when the engine refuses the player
    /// or can't start, or the player can't play.
    public func loop(_ samples: [Float]) throws {
        loopFrames = samples.count
        guard !isSilent else {
            silentStart = .now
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
        do {
            try start(at: format)
            node.stop()
            node.scheduleBuffer(buffer, at: nil, options: .loops)
            try node.playAudio()
        } catch {
            isPlaying = false
            halt()
            throw Failure.noOutput
        }
        isPlaying = true
    }

    /// Starts the engine if it isn't running, connecting the player to it
    /// the first time.
    private func start(at format: AVAudioFormat) throws {
        guard !engine.isRunning else { return }
        if engine.outputConnectionPoints(for: node, outputBus: 0).isEmpty {
            try engine.connectNode(node, to: engine.mainMixerNode, format: format)
        }
        try engine.start()
    }

    /// Stops the loop.
    public func stop() {
        guard isPlaying else { return }
        isPlaying = false
        silentStart = nil
        guard !isSilent else { return }
        halt()
    }

    private func halt() {
        node.stop()
        engine.stop()
    }

    private static func format(_ rate: Double) -> AVAudioFormat? {
        AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
    }
}
