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

    /// Schedules the beats in `source`, which the block read starting
    /// `inputOffset` frames into its input, at the output frames they become,
    /// `delay` frames later.
    mutating func schedule(
        source: Range<Int>, inputOffset: Int, block: Block, delay: Int, beatsPerBar: Int
    ) {
        let inputFrames = block.inputFrames
        let outputFrames = block.outputFrames
        guard let beats, inputFrames > 0 else { return }
        var index = beats.firstIndex(atOrAfter: source.lowerBound)
        while index < beats.frames.count, beats.frames[index] < source.upperBound,
            pendingCount < pending.count
        {
            let input = inputOffset + beats.frames[index] - source.lowerBound
            let output = Int(Double(input) * Double(outputFrames) / Double(inputFrames))
            pending[pendingCount] = Pending(
                framesFromNow: output + delay, accented: index % max(beatsPerBar, 1) == 0)
            pendingCount += 1
            index += 1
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
