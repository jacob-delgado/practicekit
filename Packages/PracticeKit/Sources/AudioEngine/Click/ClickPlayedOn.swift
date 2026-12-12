import Audio

/// The song's click played on while the song is paused, in the song's own
/// callback: its beats from where it stands, at the speed it plays, as if
/// it played on unheard. Play starts the song so its own click's first
/// lands on the next of these in the same place in a bar, which play on
/// until then: one steady click throughout, never a gap or a click twice,
/// and every bar whole, so the song comes in on the bar played on as
/// after a count-in; in a bar longer than about 4 seconds, on the next
/// beat. A change of speed while paused is followed at once.
///
/// One plain value, which the render thread keeps from block to block:
/// `BitwiseCopyable`, which the compiler checks, so it holds nothing on
/// the heap, and changing it never allocates or frees. The clicks it
/// plays sound through a ``SongClick`` of the renderer's, handed in.
/// Every change has an answer in every state, so none throws, as nothing
/// on the render thread could report it: one that doesn't concern it
/// leaves it as it is.
enum ClickPlayedOn: Equatable, Sendable, BitwiseCopyable {
    /// Not clicking.
    case silent
    /// Clicking on, counted as far as `counted`.
    case clicking(Counted)
    /// After Play: the song waits for its own first click, `songLead`
    /// song frames after where it starts, to land on the click here at
    /// song frame `handsOverAt`; this clicks up to there, then ends.
    case songWaiting(Counted, handsOverAt: Int, songLead: Int)

    /// How far a click played on has counted, as if the song played on.
    struct Counted: Equatable, Sendable, BitwiseCopyable {
        /// The song frame the next block's clicks are counted from.
        var frame: Int
        /// Song frames due but not yet counted, a block's speed being
        /// fractional.
        var pending = 0.0
    }

    /// Whether it clicks on, not yet handing over to the song.
    var isClicking: Bool {
        if case .clicking = self { true } else { false }
    }

    /// Clicks on from song frame `frame`, unless it clicks already.
    mutating func start(from frame: Int) {
        guard self == .silent else { return }
        self = .clicking(Counted(frame: frame))
    }

    /// Stops clicking; a click sounding rings out.
    mutating func stop() {
        self = .silent
    }

    /// Play was pressed: how many output frames the song, played from
    /// `songFrame` after `rest` source frames of a loop's rest, waits for
    /// its own click's first to land on the next click here in the same
    /// place in a bar, which clicks on until then. Less than a bar past
    /// the rest, or a beat in a long bar; none, and stopped, with too few
    /// beats in `click` to count on.
    mutating func handOver(
        toSongAt songFrame: Int, after rest: Int, control: PlaybackControl,
        click: borrowing SongClick, sampleRate: Double
    ) -> Int {
        let grid = control.clickGrid
        guard case .clicking(let counted) = self,
            let songs = click.click(atOrAfter: songFrame, grid: grid),
            let landing = Self.landing(
                atOrAfter: counted.frame + rest + songs.frame - songFrame,
                inBarPlaceOf: songs.number, control: control, click: click,
                sampleRate: sampleRate)
        else {
            stop()
            return 0
        }
        self = .songWaiting(counted, handsOverAt: landing, songLead: songs.frame - songFrame)
        return framesToSong(speed: control.speed) ?? 0
    }

    /// While the song waits after Play, how many output frames it waits
    /// on at `speed` for its first click to land on the click here: asked
    /// each block, so a speed changed meanwhile moves both alike; nil once
    /// handed over.
    func framesToSong(speed: Double) -> Int? {
        guard case .songWaiting(let counted, let handsOverAt, let songLead) = self else {
            return nil
        }
        let waiting = Double(handsOverAt - counted.frame - songLead) - counted.pending
        return max(0, Int((waiting / speed).rounded()))
    }

    /// The source frame of the first click at or after `frame` in the same
    /// place in `control`'s bar as click `number`: within a bar's clicks,
    /// as each click's number is one more than the last's. In a bar longer
    /// than ``longestBarWaited`` as heard, the first click: a wait of up to
    /// a bar would be long.
    private static func landing(
        atOrAfter frame: Int, inBarPlaceOf number: Int, control: PlaybackControl,
        click: borrowing SongClick, sampleRate: Double
    ) -> Int? {
        let bar = max(control.beatsPerBar, 1)
        var next = click.click(atOrAfter: frame, grid: control.clickGrid)
        if let first = next,
            let second = click.click(atOrAfter: first.frame + 1, grid: control.clickGrid)
        {
            let barSeconds = Double((second.frame - first.frame) * bar) / control.speed / sampleRate
            if barSeconds > longestBarWaited { return first.frame }
        }
        while let found = next {
            if (found.number - number).isMultiple(of: bar) { return found.frame }
            next = click.click(atOrAfter: found.frame + 1, grid: control.clickGrid)
        }
        return nil
    }

    /// The longest bar, in seconds as heard, Play waits up to for its
    /// place in the bar: the song comes in on the next beat in a longer.
    private static let longestBarWaited = 4.0

    /// Adds the clicks due in the next `frames` to `destination` through
    /// `click`, at `control`'s speed, grid, accent and volume.
    mutating func render(
        into destination: StereoDestination, frames: Int, control: PlaybackControl,
        click: inout SongClick
    ) {
        switch self {
        case .silent: break
        case .clicking(var counted):
            _ = Self.schedule(&counted, frames: frames, upTo: .max, control: control, click: &click)
            self = .clicking(counted)
        case .songWaiting(var counted, let handsOverAt, let songLead):
            let reached = Self.schedule(
                &counted, frames: frames, upTo: handsOverAt, control: control, click: &click)
            self = .songWaiting(counted, handsOverAt: handsOverAt, songLead: songLead)
            // Handed over: the song's own click carries on from here.
            if reached { stop() }
        }
        guard click.isSounding else { return }
        click.render(into: destination, frames: frames, volume: control.clickVolume)
    }

    /// Counts `counted` on by `frames` output frames at `control`'s
    /// speed, scheduling on `click` the clicks it passes before `end`:
    /// whether it reached `end`.
    private static func schedule(
        _ counted: inout Counted, frames: Int, upTo end: Int, control: PlaybackControl,
        click: inout SongClick
    ) -> Bool {
        let start = counted.frame
        counted.pending += Double(frames) * control.speed
        let input = Int(counted.pending)
        counted.pending -= Double(input)
        let last = min(start + input, end)
        if last > start {
            click.schedule(
                source: start..<last, inputOffset: 0,
                block: SongClick.Block(inputFrames: input, outputFrames: frames), delay: 0,
                control: control)
        }
        counted.frame = start + input
        return start + input >= end
    }
}
