@preconcurrency import AVFoundation
import Audio
import Metronome
import Synchronization

/// Plays the metronome through `AVAudioEngine`.
///
/// Like ``PracticePlayer``, the main actor changes the controls and the audio
/// thread renders: they share a `Mutex`-guarded control the audio thread only
/// try-locks, and atomics the audio thread publishes: the beat, for the
/// lights, and the start it played with whether that counts in, for a run
/// not to be marked before it is played.
@MainActor
public final class MetronomePlayer {
    /// Why the metronome could not start.
    public enum Failure: Error, Equatable {
        /// The sample rate cannot be played.
        case unsupportedFormat
        /// The click can't reach the output: the engine refused it, or
        /// couldn't start, as with no sound device.
        case noOutput
    }

    /// The I/O buffer asked for: 128 frames is under 3 ms at 48 kHz, against
    /// Core Audio's default of 512.
    public static let lowLatencyFrames: UInt32 = 128

    private let engine: AVAudioEngine
    private let shared: MetronomeShared
    /// The rate it renders at, for sounds made to play in it.
    public let sampleRate: Double
    private let output: PracticePlayer.Output
    private var control = MetronomeControl() {
        didSet { shared.control.withLock { $0 = control } }
    }

    /// A metronome playing to `output`. Throws
    /// ``Failure/unsupportedFormat`` when the sample rate can't be played,
    /// and ``Failure/noOutput`` when the engine refuses the click or can't
    /// start.
    public convenience init(
        output: PracticePlayer.Output = .speakers, sampleRate: Double = 48_000
    ) throws {
        try self.init(engine: AVAudioEngine(), output: output, sampleRate: sampleRate)
    }

    /// A metronome on `engine`, rendering offline: for tests, which can
    /// stop the engine as a change of sound device does.
    package convenience init(engine: AVAudioEngine, sampleRate: Double = 48_000) throws {
        try self.init(engine: engine, output: .offline, sampleRate: sampleRate)
    }

    private init(engine: AVAudioEngine, output: PracticePlayer.Output, sampleRate: Double) throws {
        self.engine = engine
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)
        else {
            throw Failure.unsupportedFormat
        }
        self.sampleRate = sampleRate
        shared = MetronomeShared(
            sounds: ClickSounds(sampleRate: sampleRate), sampleRate: sampleRate)
        let source = AVAudioSourceNode(format: format, renderBlock: shared.renderBlock())
        engine.attach(source)
        self.output = output
        do {
            try engine.connectNode(source, to: engine.mainMixerNode, format: format)
            if output == .offline {
                try engine.enableManualRenderingMode(
                    .offline, format: format, maximumFrameCount: 4_096)
            } else {
                requestLowLatency()
            }
            try engine.start()
        } catch {
            throw Failure.noOutput
        }
    }

    /// How long after a click is rendered it is heard: the device's own
    /// latency plus the I/O buffer. Nil when not playing to a device.
    public var outputLatency: Duration? {
        guard output == .speakers else { return nil }
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard rate > 0 else { return nil }
        let seconds = engine.outputNode.presentationLatency + Double(ioBufferFrames()) / rate
        return .milliseconds((seconds * 1_000).rounded())
    }

    /// Asks the device for a small I/O buffer so a click is heard sooner. A
    /// device that refuses keeps its own size; the clicks stay on time
    /// either way, only later.
    private func requestLowLatency() {
        engine.outputNode.withAudioUnit { unit in
            guard let unit = copy unit else { return }
            var frames = Self.lowLatencyFrames
            _ = AudioUnitSetProperty(
                unit, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0, &frames,
                UInt32(MemoryLayout<UInt32>.size))
        }
    }

    private func ioBufferFrames() -> UInt32 {
        engine.outputNode.withAudioUnit { unit in
            guard let unit = copy unit else { return 0 }
            var frames: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            let status = AudioUnitGetProperty(
                unit, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0, &frames,
                &size)
            return status == noErr ? frames : 0
        }
    }

    /// What it plays by; a change takes effect from the next click.
    public var settings: MetronomeSettings {
        get { control.settings }
        set { control.settings = newValue }
    }

    /// Whether it is clicking.
    public var isRunning: Bool { control.isRunning }

    /// Whether the spoken count's words are in, so it speaks instead of
    /// clicking.
    public var hasSpokenWords: Bool { shared.spoken.withLock { $0 != nil } }

    /// Hands the spoken count's words to the audio thread. They are kept
    /// for the player's life and never replaced, so the audio thread only
    /// ever takes a reference to them and never frees anything.
    public func use(_ words: SpokenWords) {
        shared.spoken.withLock { if $0 == nil { $0 = words } }
    }

    /// One start of the click, from a bar's first beat: each ``start()``
    /// makes a new one, so one start's count-in is told from another's.
    public struct Start: Equatable, Sendable {
        fileprivate let generation: Int
    }

    /// Starts from the first beat of a bar: one change of the controls, so
    /// the audio thread never takes it running on the last start's track.
    /// Returns the start, whose count-in ``isCountingIn(since:)`` reads.
    @discardableResult
    public func start() -> Start {
        var started = control
        started.isRunning = true
        started.generation += 1
        control = started
        return Start(generation: started.generation)
    }

    /// Stops clicking.
    public func stop() {
        control.isRunning = false
    }

    /// The beat in the bar (from 0) of the last click, or nil when stopped,
    /// or when the engine is stopped.
    public var beat: Int? {
        let value = shared.beat.load(ordering: .relaxed)
        return isRendering && value >= 0 ? value : nil
    }

    /// Whether `start` counts in, as the latest block left it: in the
    /// count-in bars it began with, up to the first beat after them
    /// (``ClickTrack/isCountingIn``). Never once a later start has come,
    /// while stopped, or while the engine is stopped.
    public func isCountingIn(since start: Start) -> Bool {
        guard isRendering, start.generation == control.generation else { return false }
        return shared.countIn.load(ordering: .relaxed)
            == MetronomeShared.countIn(of: start.generation, countingIn: true)
    }

    /// Whether blocks are rendered: clicking, its engine running. A change
    /// of sound device stops the engine, which nothing here starts again
    /// (#532), so what the last block published goes stale for good.
    private var isRendering: Bool { isRunning && engine.isRunning }

    /// Renders `frames` of the left channel without a sound device, for tests.
    public func renderOffline(frames: Int) throws -> [Float] {
        let format = engine.manualRenderingFormat
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
        else {
            return []
        }
        var output: [Float] = []
        var remaining = frames
        while remaining > 0 {
            let block = AVAudioFrameCount(min(remaining, 4_096))
            _ = try engine.renderOffline(block, to: buffer)
            guard let data = buffer.floatChannelData else { break }
            output += Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
            remaining -= Int(buffer.frameLength)
        }
        return output
    }
}

struct MetronomeControl: Sendable {
    var settings = MetronomeSettings()
    var isRunning = false
    /// Bumped on every start, so the audio thread begins a fresh bar.
    var generation = 0
}

/// What the main actor and the audio thread share. `control`, `beat` and
/// `countIn` are synchronized; `track`, `lastControl` and `sounds` are
/// touched only by the audio thread after initialization, which is why the
/// `@unchecked Sendable` is sound.
private final class MetronomeShared: @unchecked Sendable {
    let control = Mutex(MetronomeControl())
    let beat = Atomic<Int>(-1)
    /// The start the latest block played, and whether it counted in, as
    /// one value (``countIn(of:countingIn:)``), so a start is never read
    /// with the count-in of the one before it.
    let countIn = Atomic<Int>(0)
    /// Set once from the main actor; read by reference on the audio thread.
    let spoken = Mutex<SpokenWords?>(nil)
    private let sounds: ClickSounds
    private let sampleRate: Double
    private var lastControl = MetronomeControl()
    private var track: ClickTrack

    init(sounds: ClickSounds, sampleRate: Double) {
        self.sounds = sounds
        self.sampleRate = sampleRate
        track = ClickTrack(settings: MetronomeSettings(), sounds: sounds, sampleRate: sampleRate)
    }

    nonisolated func renderBlock() -> AVAudioSourceNodeRenderBlock {
        { [self] _, _, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard buffers.count >= 2,
                let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                let right = buffers[1].mData?.assumingMemoryBound(to: Float.self)
            else { return kAudioUnitErr_InvalidParameter }
            let frames = Int(frameCount)
            if let latest = control.withLockIfAvailable({ $0 }) { take(latest) }
            let output = UnsafeMutableBufferPointer(start: left, count: frames)
            output.initialize(repeating: 0)
            if lastControl.isRunning {
                track.render(into: output)
                beat.store(track.lastBeat.beat, ordering: .relaxed)
                countIn.store(
                    Self.countIn(of: lastControl.generation, countingIn: track.isCountingIn),
                    ordering: .relaxed)
            }
            right.update(from: left, count: frames)
            return noErr
        }
    }

    /// Start `generation`, counting in or not, as ``countIn`` holds it.
    static func countIn(of generation: Int, countingIn: Bool) -> Int {
        generation << 1 | (countingIn ? 1 : 0)
    }

    private func take(_ latest: MetronomeControl) {
        if latest.generation != lastControl.generation {
            let words = spoken.withLockIfAvailable { $0 }.flatMap { $0 }
            track = ClickTrack(
                settings: latest.settings, sounds: sounds, sampleRate: sampleRate, spoken: words)
        } else if latest.settings != lastControl.settings {
            track.apply(latest.settings)
        }
        // Words that arrived while it plays take effect from the next click.
        if latest.settings.sound == .spoken, !track.hasSpokenWords,
            let words = spoken.withLockIfAvailable({ $0 }).flatMap({ $0 })
        {
            track.use(words)
        }
        lastControl = latest
    }
}
