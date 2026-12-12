import Audio
import Metronome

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

/// Which of a song's found beats its click plays, so the click keeps the
/// song's full speed when the beats found in its drums come at a third,
/// half, twice or three times it: every third or second beat found, from
/// the one whose run of beats is struck hardest, or each gap between two
/// split in two or three. The bar's accent counts clicks from the first
/// played.
public enum ClickGrid: Equatable, Sendable {
    /// Every beat found.
    case asFound
    /// Every `every`th beat found, from beat `from` (0 is the first found),
    /// one of the first `every`.
    case thinned(every: Int, from: Int = 0)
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

    /// Whether the click plays `bpm` itself on beats found at `foundBPM`:
    /// within a BPM of the beats, or of a third, half, twice or three times
    /// them. A tempo further off, even within the leeway a grid is chosen
    /// by, clicks at the beats' tempo instead. At full speed, as the click
    /// plays the same beats at every speed.
    public static func canPlay(_ bpm: Int, onBeatsAt foundBPM: Double) -> Bool {
        let plays = ClickGrid(fullSpeedBPM: bpm, foundBPM: foundBPM).tempoBPM(ofFound: foundBPM)
        return abs(plays - Double(bpm)) <= 1
    }

    /// The tempo the beats found settle `typed` on, a tempo typed near the
    /// one `estimated` (a tab's, often rounded or another recording's):
    /// what the click plays for both, when it plays them alike and that is
    /// within `leeway` of the estimate, as a share of it. Nil when the
    /// click tells them apart, or plays something far from the estimate,
    /// as where the drums found lock to a share the click has no grid for.
    public static func tempoSettling(
        _ typed: Int, near estimated: Int, onBeatsAt foundBPM: Double, within leeway: Double
    ) -> Int? {
        let grid = ClickGrid(fullSpeedBPM: typed, foundBPM: foundBPM)
        guard grid == ClickGrid(fullSpeedBPM: estimated, foundBPM: foundBPM) else { return nil }
        let plays = grid.tempoBPM(ofFound: foundBPM)
        guard abs(plays / Double(estimated) - 1) <= leeway else { return nil }
        return Int(plays.rounded())
    }

    /// The beats in a bar for this grid, keeping `chosen` where it fits: a
    /// beat found split in three is a waltz's bar heard once, so 3 or 6
    /// clicks to the bar, never 2 or 4.
    public func beatsInABar(fitting chosen: Int) -> Int {
        guard case .split(into: 3) = self, chosen != 3, chosen != 6 else { return chosen }
        return 3
    }

    /// The grids that click at a whole share of the beats found.
    private static let shares: [ClickGrid] = [
        .thinned(every: 3), .thinned(every: 2), .split(into: 2), .split(into: 3),
    ]

    /// How near the song's tempo must be to a share of the beats found, as
    /// a share of it: a tempo finder's rounding, far from the next share.
    private static let leeway = 0.08

    /// The grid thinned from whichever of its first beats begins the run
    /// struck hardest on average, given each beat's onset `strengths`: the
    /// first beat found is often a pickup or a fill, so starting there can
    /// click every "and". The earliest wins a tie; a grid that clicks every
    /// beat found is as it was.
    public func startingOnStrongest(of strengths: [Double]) -> ClickGrid {
        guard case .thinned(let every, _) = self, every > 1 else { return self }
        let means = (0..<every).map { start in
            let run = stride(from: start, to: strengths.count, by: every).map { strengths[$0] }
            return run.isEmpty ? -Double.infinity : run.reduce(0, +) / Double(run.count)
        }
        let strongest = means.indices.max { means[$0] < means[$1] } ?? 0
        return .thinned(every: every, from: strongest)
    }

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
        if case .thinned(let every, _) = self { max(every, 1) } else { 1 }
    }

    /// The first beat found that is clicked: one of the first
    /// ``beatsPerClick``.
    private var firstClickedBeat: Int {
        guard case .thinned(_, let from) = self else { return 0 }
        return (from % beatsPerClick + beatsPerClick) % beatsPerClick
    }

    /// Whether beat `index` found is clicked.
    func clicks(beat index: Int) -> Bool {
        index >= firstClickedBeat && (index - firstClickedBeat).isMultiple(of: beatsPerClick)
    }

    /// Which click, counted from 0 at the first played, the click `part`
    /// of the way from beat `index` found to the next is.
    func clickNumber(beat index: Int, part: Int) -> Int {
        (index - firstClickedBeat) / beatsPerClick * clicksPerBeat + part
    }

    /// Where the click plays on beats found at `beats` seconds, in order,
    /// each with its number: what a drawing of the song's beats and bars
    /// lines up with, so it agrees with the click heard. A beat split in
    /// parts needs the next beat, so the last beat found has only itself.
    public func clicks(onBeatsAt beats: [Double]) -> [Click] {
        beats.indices.filter(clicks(beat:)).flatMap { index in
            let next = index + 1 < beats.count ? beats[index + 1] : nil
            let parts = next == nil ? 1 : clicksPerBeat
            return (0..<parts).map { part in
                let gap = (next ?? beats[index]) - beats[index]
                return Click(
                    seconds: beats[index] + gap * Double(part) / Double(clicksPerBeat),
                    number: clickNumber(beat: index, part: part))
            }
        }
    }

    /// One click of a song's click: when it plays, and which it is.
    public struct Click: Equatable, Sendable {
        /// When it plays, in seconds from the song's start.
        public let seconds: Double
        /// Which click it is, counted from 0 at the first played.
        public let number: Int

        /// Whether it starts one of `bar`'s bars, as the click accents it.
        public func startsABar(of bar: ClickBar) -> Bool {
            ClickBar.accents(click: number, beats: bar.beats, accentOffset: bar.accentOffset)
        }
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
        // A beat before the block may have clicks between it and the next
        // that fall within it.
        var index = max(beats.firstIndex(atOrAfter: source.lowerBound) - 1, 0)
        while let frame = beats.frame(ofBeat: index), frame < source.upperBound {
            if control.clickGrid.clicks(beat: index) {
                scheduleClicks(
                    ofBeat: index, in: source,
                    at: Placing(offset: inputOffset, block: block, delay: delay),
                    control: control)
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

    /// Schedules the clicks `control`'s grid plays from beat `index` found
    /// up to the next, those within `source`.
    private mutating func scheduleClicks(
        ofBeat index: Int, in source: Range<Int>, at placing: Placing, control: PlaybackControl
    ) {
        guard let beats, let frame = beats.frame(ofBeat: index) else { return }
        let grid = control.clickGrid
        let gap = beats.frame(ofBeat: index + 1).map { $0 - frame } ?? 0
        let parts = gap > 0 ? grid.clicksPerBeat : 1
        for part in 0..<parts where pendingCount < pending.count {
            let click = frame + gap * part / parts
            guard source.contains(click) else { continue }
            let input = placing.offset + click - source.lowerBound
            let output = Int(
                Double(input) * Double(placing.block.outputFrames)
                    / Double(placing.block.inputFrames))
            pending[pendingCount] = Pending(
                framesFromNow: output + placing.delay,
                accented: control.accents(click: grid.clickNumber(beat: index, part: part)))
            pendingCount += 1
        }
    }

    /// A click `grid` plays: the source frame it falls on, and its number,
    /// counted from 0 at the first played, which says its place in a bar.
    struct Placed {
        let frame: Int
        let number: Int
    }

    /// The first click `grid` plays at or after `frame`, counting on past
    /// the list's last beat; nil with too few beats to.
    func click(atOrAfter frame: Int, grid: ClickGrid) -> Placed? {
        guard let beats else { return nil }
        var index = max(beats.firstIndex(atOrAfter: frame) - 1, 0)
        while let start = beats.frame(ofBeat: index) {
            if grid.clicks(beat: index) {
                let gap = beats.frame(ofBeat: index + 1).map { $0 - start } ?? 0
                let parts = gap > 0 ? grid.clicksPerBeat : 1
                for part in 0..<parts where start + gap * part / parts >= frame {
                    return Placed(
                        frame: start + gap * part / parts,
                        number: grid.clickNumber(beat: index, part: part))
                }
            }
            index += 1
        }
        return nil
    }

    /// Whether a click sounds, or waits to.
    var isSounding: Bool {
        pendingCount > 0 || voicePosition < (voiceIsAccent ? accent.count : normal.count)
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

extension PlaybackControl {
    /// Whether click `number`, counted from 0 at the first played, starts a
    /// bar: every ``beatsPerBar``th, from ``accentOffset`` around the bar.
    func accents(click number: Int) -> Bool {
        ClickBar.accents(click: number, beats: beatsPerBar, accentOffset: accentOffset)
    }
}
