import Audio

/// Plays takes along with the song on the render thread, in the same
/// callback and output timeline as the song: one take frame per output
/// frame, so a take cannot drift. It only re-finds its place where the song
/// jumps (a seek, a loop wrapping, the start) or reaches a take's start;
/// those changes land `delay` frames later, as the song's own sound does
/// through the time-stretcher. Never allocates.
struct TakeVoice {
    /// A change due `framesFromNow` output frames on: play `take` from
    /// `frame`, or nothing when `take` is -1.
    private struct Change {
        var framesFromNow = 0
        var take = -1
        var frame = 0
    }

    private(set) var takes: TakeList?
    private var changes = [Change](repeating: Change(), count: 32)
    private var changeCount = 0
    private var playing = -1
    private var cursor = 0
    private var expectedSource = -1
    private var lastSpeed = 0.0
    private var lastTranspose = Semitones(0)

    /// Plays from `takes` from now on. What was playing and what was due
    /// name takes by their place in the old list, which a deleted or muted
    /// take changes, so they're forgotten; the next block finds its place
    /// in the new list, as after a seek.
    mutating func use(_ takes: TakeList) {
        self.takes = takes
        reset()
    }

    /// Forgets what was due: after a seek it belongs to the past.
    mutating func reset() {
        changeCount = 0
        playing = -1
        expectedSource = -1
    }

    /// Schedules what the song read this block, `source` from
    /// `inputOffset` into the block's input, becomes at the output: the
    /// takes that fit the speed and pitch `control` plays at.
    mutating func schedule(
        source: Range<Int>, inputOffset: Int, block: SongClick.Block, delay: Int,
        control: PlaybackControl
    ) {
        guard let takes, block.inputFrames > 0, !source.isEmpty else { return }
        let (speed, transpose) = (control.speed, control.transpose)
        let scale = Double(block.outputFrames) / Double(block.inputFrames)
        func output(at frame: Int) -> Int {
            Int(Double(inputOffset + frame - source.lowerBound) * scale) + delay
        }
        if source.lowerBound != expectedSource || speed != lastSpeed || transpose != lastTranspose {
            let found = takes.take(at: source.lowerBound, speed: speed, transpose: transpose)
            add(
                Change(
                    framesFromNow: output(at: source.lowerBound), take: found?.index ?? -1,
                    frame: found?.frame ?? 0))
        }
        for index in takes.takes.indices {
            let take = takes.takes[index]
            if take.fits(speed: speed, transpose: transpose), take.sourceStart > source.lowerBound,
                source.contains(take.sourceStart)
            {
                add(Change(framesFromNow: output(at: take.sourceStart), take: index, frame: 0))
            }
        }
        expectedSource = source.upperBound
        lastSpeed = speed
        lastTranspose = transpose
    }

    /// Mixes the takes due in the next `frames` into `destination`.
    mutating func render(into destination: StereoDestination, frames: Int, volume: Float) {
        guard let takes else { return }
        for frame in 0..<frames {
            for index in 0..<changeCount where changes[index].framesFromNow == frame {
                playing = changes[index].take
                cursor = changes[index].frame
            }
            guard takes.takes.indices.contains(playing) else { continue }
            let samples = takes.takes[playing].samples
            if cursor >= 0, cursor < samples.count {
                let sample = samples[cursor] * volume
                destination.left[frame] += sample
                destination.right[frame] += sample
            }
            cursor += 1
            if cursor >= samples.count { playing = -1 }
        }
        var kept = 0
        for index in 0..<changeCount {
            var change = changes[index]
            change.framesFromNow -= frames
            if change.framesFromNow >= 0 {
                changes[kept] = change
                kept += 1
            }
        }
        changeCount = kept
    }

    private mutating func add(_ change: Change) {
        guard changeCount < changes.count else { return }
        changes[changeCount] = change
        changeCount += 1
    }
}
