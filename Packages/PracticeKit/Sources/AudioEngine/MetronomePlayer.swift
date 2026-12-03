@preconcurrency import AVFoundation
import Audio
import Metronome
import Synchronization

/// Plays the metronome through `AVAudioEngine`.
///
/// Like ``PracticePlayer``, the main actor changes the controls and the audio
/// thread renders: they share a `Mutex`-guarded control the audio thread only
/// try-locks, and an `Atomic` beat the audio thread publishes for the lights.
@MainActor
public final class MetronomePlayer {
    /// Why the metronome could not start.
    public enum Failure: Error, Equatable {
        /// The sample rate cannot be played.
        case unsupportedFormat
    }

    private let engine = AVAudioEngine()
    private let shared: MetronomeShared
    private var control = MetronomeControl() {
        didSet { shared.control.withLock { $0 = control } }
    }

    /// A metronome playing to `output`.
    public init(output: PracticePlayer.Output = .speakers, sampleRate: Double = 48_000) throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)
        else {
            throw Failure.unsupportedFormat
        }
        shared = MetronomeShared(
            sounds: ClickSounds(sampleRate: sampleRate), sampleRate: sampleRate)
        let source = AVAudioSourceNode(format: format, renderBlock: shared.renderBlock())
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        if output == .offline {
            try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        }
        try engine.start()
    }

    /// What it plays by; a change takes effect from the next click.
    public var settings: MetronomeSettings {
        get { control.settings }
        set { control.settings = newValue }
    }

    /// Whether it is clicking.
    public var isRunning: Bool { control.isRunning }

    /// Starts from the first beat of a bar.
    public func start() {
        control.isRunning = true
        control.generation += 1
    }

    /// Stops clicking.
    public func stop() {
        control.isRunning = false
    }

    /// The beat in the bar (from 0) of the last click, or nil when stopped.
    public var beat: Int? {
        let value = shared.beat.load(ordering: .relaxed)
        return isRunning && value >= 0 ? value : nil
    }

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

/// What the main actor and the audio thread share. `control` and `beat` are
/// synchronized; `track`, `lastControl` and `sounds` are touched only by the
/// audio thread after initialization, which is why the `@unchecked Sendable`
/// is sound.
private final class MetronomeShared: @unchecked Sendable {
    let control = Mutex(MetronomeControl())
    let beat = Atomic<Int>(-1)
    private let sounds: ClickSounds
    private let sampleRate: Double
    private var lastControl = MetronomeControl()
    private var track: ClickTrack

    init(sounds: ClickSounds, sampleRate: Double) {
        self.sounds = sounds
        self.sampleRate = sampleRate
        track = ClickTrack(settings: MetronomeSettings(), sounds: sounds, sampleRate: sampleRate)
    }

    func renderBlock() -> AVAudioSourceNodeRenderBlock {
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
            }
            right.update(from: left, count: frames)
            return noErr
        }
    }

    private func take(_ latest: MetronomeControl) {
        if latest.generation != lastControl.generation {
            track = ClickTrack(settings: latest.settings, sounds: sounds, sampleRate: sampleRate)
        } else if latest.settings != lastControl.settings {
            track.apply(latest.settings)
        }
        lastControl = latest
    }
}
