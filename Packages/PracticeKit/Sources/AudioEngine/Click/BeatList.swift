/// A song's beats as source frames, handed to the render thread once and
/// never replaced, so the audio thread only ever holds a reference to it.
/// Past the last found, they go on at the tempo of the last few, worked
/// out as asked, not the last gap alone, which may be a push or a fill:
/// as a song's last notes ring out, and paused at its end, a click that's
/// on still keeps time.
public final class BeatList: Sendable {
    /// Each beat's source frame, in order.
    let frames: [Int]
    /// The gap the beats past the last found go on at, in source frames:
    /// the mean of the last few found; nil with too few, or too close, to
    /// go on from.
    private let gapPastTheLast: Double?

    /// The beats at `frames`, sorted.
    public init(frames: [Int]) {
        self.frames = frames.sorted()
        gapPastTheLast = Self.meanGap(endingThe: self.frames)
    }

    /// Which click `grid` played last at or before `frame`, counted from
    /// 0 at the first played, for the beat lights; nil before the first.
    public func lastClick(atOrBefore frame: Int, grid: ClickGrid) -> Int? {
        var index = firstIndex(atOrAfter: frame + 1) - 1
        // Back to the last beat clicked: at most every third is.
        while index >= 0, !grid.clicks(beat: index) { index -= 1 }
        guard index >= 0, let start = self.frame(ofBeat: index) else { return nil }
        let gap = self.frame(ofBeat: index + 1).map { $0 - start } ?? 0
        let part =
            gap > 0 ? min((frame - start) * grid.clicksPerBeat / gap, grid.clicksPerBeat - 1) : 0
        return grid.clickNumber(beat: index, part: max(part, 0))
    }

    /// How many of the last gaps between beats found set the tempo they
    /// go on at: enough to steady it, few enough to follow a song that
    /// drifted.
    private static let gapsKept = 4

    /// The mean of the last ``gapsKept`` gaps between `frames`, sorted;
    /// nil with fewer than two, or closer than a frame apart.
    private static func meanGap(endingThe frames: [Int]) -> Double? {
        let last = frames.suffix(gapsKept + 1)
        guard let first = last.first, let final = last.last, last.count > 1 else { return nil }
        let gap = Double(final - first) / Double(last.count - 1)
        return gap >= 1 ? gap : nil
    }

    /// Beat `index`'s source frame: one found, or past the last, on at
    /// the tempo of the last few. Nil before the first, and past the last
    /// with none to go on at.
    func frame(ofBeat index: Int) -> Int? {
        guard index >= 0 else { return nil }
        if index < frames.count { return frames[index] }
        guard let last = frames.last, let gap = gapPastTheLast else { return nil }
        return Self.frame(beatsPast: index - frames.count + 1, last, gap: gap)
    }

    /// The index of the first beat at or after `frame`, counting on past
    /// the last at the tempo of the last few; past the last with none to
    /// go on at, the list's count.
    func firstIndex(atOrAfter frame: Int) -> Int {
        if let last = frames.last, frame > last, let gap = gapPastTheLast {
            return frames.count - 1 + Self.beatsPast(last, toReach: frame, gap: gap)
        }
        var low = 0
        var high = frames.count
        while low < high {
            let middle = (low + high) / 2
            if frames[middle] < frame { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// The source frame `beats` beats past `last`, `gap` apart, rounded
    /// from the one tempo so none drifts.
    private static func frame(beatsPast beats: Int, _ last: Int, gap: Double) -> Int {
        last + Int((Double(beats) * gap).rounded())
    }

    /// The fewest beats past `last`, `gap` apart, that reach `frame`,
    /// after it: worked out, then stepped to what ``frame(beatsPast:_:gap:)``
    /// rounds to.
    private static func beatsPast(_ last: Int, toReach frame: Int, gap: Double) -> Int {
        var beats = max(1, Int(((Double(frame - last) - 0.5) / gap).rounded(.up)))
        if beats > 1, Self.frame(beatsPast: beats - 1, last, gap: gap) >= frame { beats -= 1 }
        if Self.frame(beatsPast: beats, last, gap: gap) < frame { beats += 1 }
        return beats
    }
}
