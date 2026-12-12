/// Which song frame the renderer's output plays at each output frame.
///
/// The stretcher puts out what it was fed a delay later, so the frame being
/// read is not the frame being heard. The renderer notes each stretch it
/// reads, placed at the output frame where it will sound; this answers what
/// sounds at any output frame from there on. Output frames count only those
/// the stretcher played, so a pause takes none. Fixed storage: the render
/// thread updates it without allocating.
struct HeardTimeline {
    /// Song frames heard one after another from output frame `start`.
    private struct Span {
        var start: Double
        var source: Range<Int>
        /// Song frames per output frame.
        var rate: Double
        /// The loop's completed passes while it plays, and once it ends.
        var passes: Int
        var passesAtEnd: Int
    }

    private var spans: [Span]
    /// The newest span's index in `spans`, which wraps around, and how many
    /// of them are in use.
    private var newest = 0
    private var used = 0
    /// What is heard before output frame `output`: where a jump went, or
    /// where the sound paused, standing still.
    private var floor = (output: 0.0, playhead: Playhead(frame: 0, rate: 0))

    /// Room for `capacity` spans; past it the oldest go, so it must hold
    /// every stretch that can still be waiting to sound.
    init(capacity: Int) {
        spans = Array(
            repeating: Span(start: 0, source: 0..<0, rate: 0, passes: 0, passesAtEnd: 0),
            count: capacity)
    }

    /// Starts over at song frame `frame` from output frame `output`, after
    /// a jump: what was waiting to sound before it never will.
    mutating func restart(at frame: Int, passes: Int, output: Int) {
        used = 0
        floor = (Double(output), Playhead(frame: Double(frame), rate: 0, completedPasses: passes))
    }

    /// Holds what is heard at output frame `output` for any earlier one: the
    /// sound resumes there, and a listener still behind it hears the pause.
    mutating func resume(at output: Int) {
        var held = heard(at: Double(output))
        held.rate = 0
        floor = (Double(output), held)
    }

    /// Notes that song frames `source` sound from output frame `start` on,
    /// `rate` of them per output frame, with the loop `passes` times
    /// around, and once more after them if they end a pass.
    mutating func add(
        _ source: Range<Int>, from start: Double, rate: Double, passes: Int, endsPass: Bool
    ) {
        guard !source.isEmpty else { return }
        let passesAtEnd = passes + (endsPass ? 1 : 0)
        if used > 0, spans[newest].source.upperBound == source.lowerBound,
            spans[newest].rate == rate, spans[newest].passes == passes
        {
            spans[newest].source = spans[newest].source.lowerBound..<source.upperBound
            spans[newest].passesAtEnd = passesAtEnd
            return
        }
        newest = (newest + 1) % spans.count
        spans[newest] = Span(
            start: start, source: source, rate: rate, passes: passes, passesAtEnd: passesAtEnd)
        used = min(used + 1, spans.count)
    }

    /// How many output frames before `output` the latest stretch begun by
    /// then ended, the sound standing at its end since, as through a rest
    /// between the loop's passes; 0 while it still sounds.
    func framesStanding(at output: Double) -> Double {
        guard output >= floor.output else { return 0 }
        for back in 0..<used {
            let span = spans[(newest - back + spans.count) % spans.count]
            guard span.start <= output, span.rate > 0 else { continue }
            let end = span.start + Double(span.source.count) / span.rate
            return max(0, output - end)
        }
        return 0
    }

    /// What sounds at output frame `output`: the latest stretch begun by
    /// then, or what was heard before them all.
    func heard(at output: Double) -> Playhead {
        guard output >= floor.output else { return floor.playhead }
        for back in 0..<used {
            let span = spans[(newest - back + spans.count) % spans.count]
            guard span.start <= output else { continue }
            let frame = Double(span.source.lowerBound) + (output - span.start) * span.rate
            let end = Double(span.source.upperBound)
            return frame < end
                ? Playhead(frame: frame, rate: span.rate, completedPasses: span.passes)
                : Playhead(frame: end, rate: 0, completedPasses: span.passesAtEnd)
        }
        return floor.playhead
    }
}
