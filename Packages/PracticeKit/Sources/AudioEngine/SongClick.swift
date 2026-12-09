import Audio
import Metronome

/// A song's beats as source frames, handed to the render thread once and
/// never replaced, so the audio thread only ever holds a reference to it.
public final class BeatList: Sendable {
    /// Each beat's source frame, in order.
    let frames: [Int]

    /// The beats at `frames`, sorted.
    public init(frames: [Int]) {
        self.frames = frames.sorted()
    }

    /// The index of the first beat at or after `frame`.
    func firstIndex(atOrAfter frame: Int) -> Int {
        var low = 0
        var high = frames.count
        while low < high {
            let middle = (low + high) / 2
            if frames[middle] < frame { low = middle + 1 } else { high = middle }
        }
        return low
    }
}

/// Which of a song's found beats its click plays, so the click keeps the
/// song's full speed when the beats found in its drums come at a third,
/// half, twice or three times it: every third or second beat found, or
/// each gap between two split in two or three. The first beat found, taken
/// as a bar's first, is always a click, and the bar's accent counts clicks.
public enum ClickGrid: Equatable, Sendable {
    /// Every beat found.
    case asFound
    /// Every `every`th beat found, from the first.
    case thinned(every: Int)
    /// Each beat found and `into` − 1 more evenly between it and the next.
    case split(into: Int)

    /// The grid that clicks at `fullSpeedBPM`, the song's tempo, on beats
    /// found at `foundBPM`: one a whole share of the other, within about
    /// 8%, or else the beats as found.
    public init(fullSpeedBPM: Int?, foundBPM: Double?) {
        guard let fullSpeedBPM, let foundBPM, foundBPM > 0 else {
            self = .asFound
            return
        }
        let ratio = Double(fullSpeedBPM) / foundBPM
        self = Self.shares.first { abs(ratio / $0.multiple - 1) <= Self.leeway } ?? .asFound
    }

    /// The grids that click at a whole share of the beats found.
    private static let shares: [ClickGrid] = [
        .thinned(every: 3), .thinned(every: 2), .split(into: 2), .split(into: 3),
    ]

    /// How near the song's tempo must be to a share of the beats found, as
    /// a share of it: a tempo finder's rounding, far from the next share.
    private static let leeway = 0.08

    /// The tempo the click plays at, for beats found at `foundBPM`.
    public func tempoBPM(ofFound foundBPM: Double) -> Double {
        foundBPM * multiple
    }

    /// How many times the tempo of the beats found the click's is.
    private var multiple: Double { Double(clicksPerBeat) / Double(beatsPerClick) }

    /// Clicks for each beat found that is clicked.
    var clicksPerBeat: Int {
        if case .split(let parts) = self { max(parts, 1) } else { 1 }
    }

    /// Beats found to each one clicked.
    var beatsPerClick: Int {
        if case .thinned(let every) = self { max(every, 1) } else { 1 }
    }
}

/// The click that follows a song's own beats, rendered in the song's
/// callback so it stays locked to the music at any speed. Beats are found in
/// the source frames each block reads and placed at the output frame they
/// become, plus the time-stretcher's delay; the click itself is mixed after
/// the stretcher, so it stays sharp and is never transposed. Never allocates
/// while rendering.
struct SongClick {
    private struct Pending {
        var framesFromNow = 0
        var accented = false
    }

    private let accent: [Float]
    private let normal: [Float]
    private(set) var beats: BeatList?
    private var pending = [Pending](repeating: Pending(), count: 32)
    private var pendingCount = 0
    private var voiceIsAccent = false
    private var voicePosition = Int.max

    init(sampleRate: Double) {
        let sounds = ClickSounds(sampleRate: sampleRate)
        accent = sounds.samples(of: .click, accented: true)
        normal = sounds.samples(of: .click, accented: false)
    }

    mutating func use(_ beats: BeatList) {
        self.beats = beats
    }

    /// Forgets clicks waiting to sound: after a seek they belong to the past.
    mutating func reset() {
        pendingCount = 0
        voicePosition = Int.max
    }

    /// One block's shape: the source frames it read and the output frames
    /// it wrote.
    struct Block {
        let inputFrames: Int
        let outputFrames: Int
    }

    /// Schedules the clicks in `source`, which the block read starting
    /// `inputOffset` frames into its input, at the output frames they become,
    /// `delay` frames later: the beats `control`'s click grid plays, its
    /// bar's first accented.
    mutating func schedule(
        source: Range<Int>, inputOffset: Int, block: Block, delay: Int, control: PlaybackControl
    ) {
        guard let beats, block.inputFrames > 0 else { return }
        let grid = control.clickGrid
        // A beat before the block may have clicks between it and the next
        // that fall within it.
        var index = max(beats.firstIndex(atOrAfter: source.lowerBound) - 1, 0)
        while index < beats.frames.count, beats.frames[index] < source.upperBound {
            if index.isMultiple(of: grid.beatsPerClick) {
                scheduleClicks(
                    ofBeat: index, in: source,
                    at: Placing(offset: inputOffset, block: block, delay: delay),
                    grid: grid, beatsPerBar: control.beatsPerBar)
            }
            index += 1
        }
    }

    /// Where a block's source frames are heard: `offset` into its input,
    /// shaped as `block`, `delay` frames late.
    private struct Placing {
        let offset: Int
        let block: Block
        let delay: Int
    }

    /// Schedules the clicks `grid` plays from beat `index` found up to the
    /// next, those within `source`.
    private mutating func scheduleClicks(
        ofBeat index: Int, in source: Range<Int>, at placing: Placing, grid: ClickGrid,
        beatsPerBar: Int
    ) {
        guard let beats else { return }
        let frame = beats.frames[index]
        let gap = index + 1 < beats.frames.count ? beats.frames[index + 1] - frame : 0
        let parts = gap > 0 ? grid.clicksPerBeat : 1
        for part in 0..<parts where pendingCount < pending.count {
            let click = frame + gap * part / parts
            guard source.contains(click) else { continue }
            let input = placing.offset + click - source.lowerBound
            let output = Int(
                Double(input) * Double(placing.block.outputFrames)
                    / Double(placing.block.inputFrames))
            let number = index / grid.beatsPerClick * grid.clicksPerBeat + part
            pending[pendingCount] = Pending(
                framesFromNow: output + placing.delay,
                accented: number % max(beatsPerBar, 1) == 0)
            pendingCount += 1
        }
    }

    /// Mixes the clicks due in the next `frames` into `destination`.
    mutating func render(into destination: StereoDestination, frames: Int, volume: Float) {
        for frame in 0..<frames {
            for index in 0..<pendingCount where pending[index].framesFromNow == frame {
                voiceIsAccent = pending[index].accented
                voicePosition = 0
            }
            let voice = voiceIsAccent ? accent : normal
            if voicePosition < voice.count {
                let sample = voice[voicePosition] * volume
                destination.left[frame] += sample
                destination.right[frame] += sample
                voicePosition += 1
            }
        }
        var kept = 0
        for index in 0..<pendingCount {
            var waiting = pending[index]
            waiting.framesFromNow -= frames
            if waiting.framesFromNow >= 0 {
                pending[kept] = waiting
                kept += 1
            }
        }
        pendingCount = kept
    }
}
