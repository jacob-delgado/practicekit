@preconcurrency import AVFoundation
import Synchronization
import Tuner

/// Plays plucked notes and chords: the tuner's reference string, Learn's
/// and the Quiz's notes and chords, the chord step's, and a scale or
/// chords over a drone, rendered whole (``play(_:)``). Each is a string
/// made with the Karplus-Strong method (`PluckedString`), so no recorded
/// audio is needed. Each starts while the one before dies away under it,
/// over 50 ms, as a guitarist's last note does under the next
/// (`ToneVoices`), so a melody's notes never click as the next begins.
@MainActor
public final class ReferenceTone {
    private static let sampleRate = 48_000.0
    private let engine: AVAudioEngine
    /// The tone's node and the format it renders at: none if 48 kHz mono
    /// can't be made, when every sound goes unheard, as with no sound
    /// device, rather than rendered at the device's rate, which the
    /// voices' die-away, counted at 48 kHz, would get wrong.
    private let output: Output?
    private let shared: ToneShared
    private let isSilent: Bool
    /// How many orders were handed over: the latest's number.
    private var orders = 0
    /// Every sound handed over, by its order's number, kept until the
    /// render thread has let it go (``ToneShared/heldFrom``), so the last
    /// reference to its samples is never dropped there.
    private var handed: [(number: Int, samples: ToneSamples)] = []
    /// Until when the latest sound plays, if it does, out of the device
    /// too: its output's latency counts, which over AirPlay can be seconds.
    /// Nil once it was stopped, or with none heard, the tone silent or the
    /// engine refusing it.
    public private(set) var soundsUntil: ContinuousClock.Instant?

    /// A tone player; `silent` renders nothing audible, for tests.
    /// Nothing is connected until the first sound.
    public convenience init(silent: Bool = false) {
        self.init(engine: AVAudioEngine(), silent: silent)
    }

    /// A tone player on `engine`: for tests, one in manual rendering mode,
    /// which plays with no sound device.
    package init(engine: AVAudioEngine, silent: Bool = false) {
        self.engine = engine
        isSilent = silent
        let shared = ToneShared(sampleRate: Self.sampleRate)
        self.shared = shared
        output = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1).map {
            Output(
                source: AVAudioSourceNode(format: $0, renderBlock: shared.renderBlock()), format: $0
            )
        }
        if let output { engine.attach(output.source) }
    }

    /// The tone's node, and the format it renders at.
    private struct Output {
        let source: AVAudioSourceNode
        let format: AVAudioFormat
    }

    /// Stops the audio before the sounds kept for the render thread go
    /// with the tone, as stored properties' order, or anything else that
    /// holds the engine, would otherwise decide.
    isolated deinit {
        engine.stop()
    }

    /// Plucks a string sounding `note` (MIDI, A4 is 69) with A4 at
    /// `pitchOfA`, the person's, ringing four seconds: long enough to
    /// hear the tuner's reference beside the string tuned to it.
    public func pluck(_ note: Int, at pitchOfA: PitchOfA) {
        guard !isSilent else { return }
        sound(Self.pluck(hertz: pitchOfA.hertz(ofMIDI: note), sampleRate: rate, seconds: 4))
    }

    /// Strums strings sounding `notes` (MIDI), lowest first, a little
    /// apart, as a chord, with A4 at `pitchOfA`: for hearing a chord shape
    /// or a change.
    public func strum(_ notes: [Int], at pitchOfA: PitchOfA) {
        guard !notes.isEmpty else { return }
        play(Self.strum(notes, at: pitchOfA, sampleRate: rate))
    }

    /// The rate ``play(_:)`` expects its samples at.
    public var rate: Double { Self.sampleRate }

    /// Plays `samples`, rendered at ``rate``, once, as whatever was
    /// playing dies away: a scale over a drone, say.
    public func play(_ samples: [Float]) {
        guard !isSilent else { return }
        sound(samples)
    }

    /// Stops whatever is playing, letting it die away over 50 ms: a pluck,
    /// a strum, or samples such as a scale over a drone.
    public func stop() {
        hand(nil)
        soundsUntil = nil
    }

    /// Plays `samples` as whatever was playing dies away.
    private func sound(_ samples: [Float]) {
        guard let output else { return }
        do {
            try startEngine(connecting: output)
            hand(samples)
            let length = Double(samples.count) / rate
            soundsUntil = .now + .seconds(length + engine.outputNode.presentationLatency)
        } catch {
            // Carrying on unheard: the engine refuses the tone, or can't
            // start, only with no sound device. No state depends on the
            // tone, but the tuner's reference, a lesson's note, a Quiz ear
            // question or the chord step goes silent, and nothing says so
            // yet (#580); the next sound starts the engine again.
            stop()
        }
    }

    /// Starts the engine if it isn't running, connecting the tone's
    /// `output` to it the first time.
    private func startEngine(connecting output: Output) throws {
        guard !engine.isRunning else { return }
        try engine.connectToMainMixerIfUnconnected(output.source, format: output.format)
        try engine.start()
    }

    /// Hands the render thread `samples` to start, or, with none, a stop,
    /// keeping the samples until it lets them go, and letting go of those
    /// it has.
    private func hand(_ samples: [Float]?) {
        orders += 1
        let heldFrom = shared.heldFrom.load(ordering: .acquiring)
        handed.removeAll { $0.number < heldFrom }
        let sound = samples.map(ToneSamples.init)
        if let sound { handed.append((orders, sound)) }
        let order = ToneOrder(number: orders, samples: sound)
        shared.order.withLock { $0 = order }
    }

    /// The samples of a strum of `notes` (MIDI) with A4 at `pitchOfA`:
    /// each string plucked `spread` seconds after the one before, mixed and
    /// kept within -1 to 1.
    public nonisolated static func strum(
        _ notes: [Int], at pitchOfA: PitchOfA, sampleRate: Double, spread: Double = 0.025,
        seconds: Double = 2
    ) -> [Float] {
        let offset = Int(sampleRate * spread)
        var mix = [Float](repeating: 0, count: Int(sampleRate * seconds) + offset * notes.count)
        for (index, note) in notes.enumerated() {
            let pitch = pitchOfA.hertz(ofMIDI: note)
            for (frame, sample) in pluck(hertz: pitch, sampleRate: sampleRate, seconds: seconds)
                .enumerated()
            {
                mix[index * offset + frame] += sample
            }
        }
        let peak = mix.map(abs).max() ?? 0
        return peak > 0.9 ? mix.map { $0 * 0.9 / peak } : mix
    }

    /// A string plucked at `hertz` (``PluckedString``), its noise new each
    /// time, as a real string's pluck never sounds quite the same twice.
    private nonisolated static func pluck(
        hertz: Double, sampleRate: Double, seconds: Double
    ) -> [Float] {
        PluckedString.samples(
            hertz: hertz, sampleRate: sampleRate, frames: Int(sampleRate * seconds),
            seed: Int.random(in: 0...Int.max))
    }
}

/// What the main actor last asked of the render thread: `samples` to
/// start, whatever sounds dying away under them, or, with none, a stop.
/// `number` only grows, so the render thread acts on each order once.
private struct ToneOrder: Sendable {
    var number = 0
    var samples: ToneSamples?
}

/// What the main actor and the render thread share: the latest order,
/// which the render thread try-locks, and how far it has let go of the
/// sounds it was handed. The voices and the order applied are touched
/// only by the render thread, or, out of any engine, by the offline
/// render's caller, which is why `@unchecked Sendable` is sound.
private final class ToneShared: @unchecked Sendable {
    let order = Mutex(ToneOrder())
    /// The number of the oldest order whose sound the render thread may
    /// still hold, the order it applied last included: every sound
    /// numbered below it, the main actor may let go.
    let heldFrom = Atomic<Int>(0)
    private var voices: ToneVoices
    private var applied = 0

    init(sampleRate: Double) {
        voices = ToneVoices(sampleRate: sampleRate)
    }

    nonisolated func renderBlock() -> AVAudioSourceNodeRenderBlock {
        { [self] _, _, frameCount, bufferList in
            RenderThreadMark.whileRendering { render(frameCount, into: bufferList) }
        }
    }

    /// Renders `frameCount` frames of the voices into `bufferList`'s
    /// every channel, acting first on the latest order, if new.
    private func render(
        _ frameCount: AVAudioFrameCount, into bufferList: UnsafeMutablePointer<AudioBufferList>
    ) -> OSStatus {
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        guard let first = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else {
            return kAudioUnitErr_InvalidParameter
        }
        let frames = Int(frameCount)
        takeLatestOrder()
        voices.render(into: UnsafeMutableBufferPointer(start: first, count: frames))
        for index in buffers.indices.dropFirst() {
            buffers[index].mData?.assumingMemoryBound(to: Float.self)
                .update(from: first, count: frames)
        }
        heldFrom.store(min(applied, voices.oldest ?? applied), ordering: .releasing)
        return noErr
    }

    /// Acts on the latest order, once: a function of its own, so the copy
    /// it takes is gone before ``heldFrom`` says what is held.
    private func takeLatestOrder() {
        guard let latest = order.withLockIfAvailable({ $0 }), latest.number != applied else {
            return
        }
        applied = latest.number
        if let samples = latest.samples {
            voices.start(samples, number: latest.number)
        } else {
            voices.dieAway()
        }
    }
}
