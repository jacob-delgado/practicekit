import Foundation

/// What the main actor asks of the looper, as one value the render thread
/// reads at the start of each block. Each request is a counter the render
/// thread acts on once.
public struct LooperControl: Equatable, Sendable {
    /// Beats a minute of the groove or click.
    public var bpm = 90.0
    /// Bars a loop lasts: 1, 2 or 4.
    public var bars = 2
    /// The backing's level: 0 silent, 1 full.
    public var backingVolume: Float = 0.8
    /// The loop's level.
    public var loopVolume: Float = 1
    /// Record (the first loop) or overdub (a layer) from the next bar or loop start.
    public var record = 0
    /// Remove the newest layer.
    public var undo = 0
    /// Remove every layer.
    public var clear = 0

    /// Nothing asked yet.
    public init() {}
}

/// The looper on the render thread: a clock in bars, the backing (a groove
/// bar or a click) on it, and up to eight layers of loop played on it. A
/// recording starts on the next bar (an overdub on the next loop start)
/// and lasts one loop. Everything is allocated up front.
public final class LoopTrack {
    /// What the looper is doing.
    public enum Phase: Int, Sendable {
        case empty, armed, recording, looping
    }

    /// The most layers kept.
    public static let maximumLayers = 8

    /// Frames a second.
    public let sampleRate: Double
    /// Frames rendered since the looper started: its clock.
    public private(set) var frame = 0
    /// Empty, waiting for its bar, recording, or looping.
    public private(set) var phase = Phase.empty
    /// Finished layers.
    public private(set) var layerCount = 0
    /// Frames in the loop, once the first is recorded.
    public private(set) var loopFrames = 0

    private let layers: [UnsafeMutableBufferPointer<Float>]
    private var groove: [Float] = []
    private var applied = LooperControl()
    private var recordStart = 0
    private var loopStart = 0
    /// The layer being recorded and how long it takes captures: guitar
    /// reaches the looper a little after it is played, so the end of a
    /// recording still arrives once its loop is playing.
    private var target: Int?
    private var acceptsUntil = 0
    /// The Record requests left out by the rig's stops, up to this count:
    /// one not armed yet by then never is.
    private var recordsLeftOut = 0

    /// A looper at `sampleRate` holding loops up to `maximumSeconds` long.
    public init(sampleRate: Double, maximumSeconds: Double = 24) {
        self.sampleRate = sampleRate
        let capacity = Int(maximumSeconds * sampleRate)
        layers = (0..<Self.maximumLayers).map { _ in
            let layer = UnsafeMutableBufferPointer<Float>.allocate(capacity: capacity)
            layer.initialize(repeating: 0)
            return layer
        }
    }

    deinit {
        layers.forEach { $0.deallocate() }
    }

    /// Frames in one bar of four beats at `bpm`.
    public static func framesPerBar(bpm: Double, sampleRate: Double) -> Int {
        Int((60 / bpm * 4 * sampleRate).rounded())
    }

    private var framesPerBar: Int { Self.framesPerBar(bpm: applied.bpm, sampleRate: sampleRate) }

    /// Uses `bar` (one bar of groove at the control's tempo) as the backing;
    /// empty for a click. Called on the render thread with an array its
    /// sender keeps alive.
    public func use(groove bar: [Float]) {
        groove = bar
    }

    /// Fills `out` with the next `frames` of backing and loop under `control`.
    public func render(_ control: LooperControl, into out: UnsafeMutableBufferPointer<Float>) {
        apply(control)
        let frames = out.count
        for index in 0..<frames {
            let now = frame + index
            out[index] =
                backing(at: now) * control.backingVolume + loop(at: now) * control.loopVolume
        }
        advance(by: frames)
    }

    /// The rig's engine stopped, and the looper's clock with it: called on
    /// the render thread before its first block after the engine runs
    /// again. The layer armed or being recorded, which the guitar no longer
    /// reached, is left out, the layers recorded kept, and so is every
    /// Record asked by the stop, `recordsAsked`, not taken up yet. The
    /// clock goes back to the loop's top, which the drums' bar starts on
    /// too, as a hardware looper's loop plays from its top when started
    /// again; no layer takes guitar until the next is armed.
    public func rigStopped(recordsAsked: Int) {
        leaveOutTheTake()
        recordsLeftOut = max(recordsLeftOut, recordsAsked)
        if loopFrames > 0 { frame = loopStart }
    }

    /// Stop Looper took the looper out of the rig as it played: called on
    /// the render thread before its first block after it goes in again,
    /// in place of ``rigStopped(recordsAsked:)``, which this is but for
    /// one thing. An overdub being recorded ends where Stop was pressed
    /// and is kept, the rest of its pass silent, as a hardware looper
    /// punches out, for Undo to take off; one armed, which recorded
    /// nothing, or a first loop not finished, is left out.
    public func takenOut(recordsAsked: Int) {
        if phase == .recording, layerCount > 0 { layerCount += 1 }
        rigStopped(recordsAsked: recordsAsked)
    }

    /// Writes captured guitar, `samples` played at clock frame `start`
    /// (latency already taken off), into the layer being recorded.
    public func capture(_ samples: UnsafeBufferPointer<Float>, at start: Int) {
        guard let target, frame < acceptsUntil else { return }
        let length = recordingLength
        let layer = layers[target]
        for (index, sample) in samples.enumerated() {
            let at = start + index
            guard at >= recordStart, at < recordStart + length else { continue }
            layer[(at - loopStart) % length] = sample
        }
    }

    /// The length of the loop being recorded: the loop's, or the first's.
    private var recordingLength: Int { loopFrames > 0 ? loopFrames : applied.bars * framesPerBar }

    private func apply(_ control: LooperControl) {
        defer { applied = control }
        if control.clear != applied.clear {
            layerCount = 0
            loopFrames = 0
            target = nil
            phase = .empty
        }
        if control.undo != applied.undo {
            undo()
        }
        if control.record != applied.record, control.record > recordsLeftOut,
            phase == .empty || phase == .looping,
            layerCount < Self.maximumLayers
        {
            arm(bars: control.bars, bpm: control.bpm)
        }
    }

    /// Undo, as on a hardware looper: an overdub armed or being recorded
    /// is cancelled, the layers before it looping on; otherwise the
    /// newest layer comes off.
    private func undo() {
        if phase == .armed || phase == .recording {
            leaveOutTheTake()
        } else if layerCount > 0, phase == .looping {
            layerCount -= 1
            if target == layerCount { target = nil }
            if layerCount == 0 {
                loopFrames = 0
                phase = .empty
            }
        }
    }

    /// Leaves out the layer armed or being recorded, if any, the layers
    /// before it looping on, or, with none, the looper empty; and closes
    /// every layer to guitar, a finished one's late capture too, whose
    /// window, counted in clock frames, a stop's rewind puts ahead again.
    private func leaveOutTheTake() {
        target = nil
        acceptsUntil = 0
        phase = layerCount > 0 ? .looping : .empty
    }

    /// The next bar (or, with a loop playing, the next loop start).
    private func arm(bars: Int, bpm: Double) {
        let bar = Self.framesPerBar(bpm: bpm, sampleRate: sampleRate)
        if loopFrames == 0 {
            recordStart = (frame + bar - 1) / bar * bar
            loopStart = recordStart
        } else {
            let into = (frame - loopStart) % loopFrames
            recordStart = into == 0 ? frame : frame + loopFrames - into
        }
        layers[layerCount].update(repeating: 0)
        target = layerCount
        acceptsUntil = recordStart + (loopFrames > 0 ? loopFrames : bars * bar) + Int(sampleRate)
        phase = .armed
    }

    private func advance(by frames: Int) {
        frame += frames
        let length = recordingLength
        if phase == .armed, frame > recordStart { phase = .recording }
        if phase == .recording, frame >= recordStart + length {
            if loopFrames == 0 { loopFrames = length }
            layerCount += 1
            phase = .looping
        }
    }

    private func backing(at frame: Int) -> Float {
        let bar = framesPerBar
        guard bar > 0 else { return 0 }
        let inBar = frame % bar
        if !groove.isEmpty { return groove[inBar % groove.count] }
        // A click: a short tick on each beat, higher on the first.
        let beat = bar / 4
        let inBeat = inBar % beat
        let ticks = Int(0.03 * sampleRate)
        guard inBeat < ticks else { return 0 }
        let hertz = inBar < beat ? 1_760.0 : 1_320.0
        let envelope = 1 - Double(inBeat) / Double(ticks)
        return Float(sin(2 * .pi * hertz * Double(inBeat) / sampleRate) * envelope * 0.5)
    }

    private func loop(at frame: Int) -> Float {
        guard loopFrames > 0, frame >= loopStart else { return 0 }
        let position = (frame - loopStart) % loopFrames
        var sum: Float = 0
        for index in 0..<layerCount { sum += layers[index][position] }
        return sum
    }
}
