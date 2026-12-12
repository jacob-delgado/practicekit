import Audio

/// The song's click played on while the song is paused, in the song's own
/// callback: its beats from where it stands, at the speed it plays, as if
/// it played on unheard. Play starts the song so its own click's first
/// lands on the next of these in the same place in a bar, which play on
/// until then: one steady click throughout, never a gap or a click twice,
/// and every bar whole, so the song comes in on the preview's bar as
/// after a count-in; in a bar longer than about 4 seconds, on the next
/// beat. A change of speed while paused is followed at once.
/// Never allocates while rendering.
struct ClickPreview {
    private var click: SongClick
    private let sampleRate: Double
    /// The song frame the next block's clicks are counted from, as if the
    /// song played on; nil while it doesn't click.
    private var position: Int?
    /// Song frames due but not yet counted, a block's speed being
    /// fractional.
    private var pendingInput = 0.0
    /// After Play, the song frame whose click is the song's own: it clicks
    /// up to there, then ends.
    private var handsOverAt: Int?
    /// After Play, the song frames from where the song starts to its own
    /// first click.
    private var songLead = 0

    init(sampleRate: Double) {
        click = SongClick(sampleRate: sampleRate)
        self.sampleRate = sampleRate
    }

    /// Takes the song's beats; called on the render thread with a list
    /// that is never replaced.
    mutating func use(_ beats: BeatList) {
        click.use(beats)
    }

    /// Whether it clicks on, not yet handing over to the song.
    var isClicking: Bool { position != nil && handsOverAt == nil }

    /// Clicks on from song frame `frame`, unless it clicks already.
    mutating func start(from frame: Int) {
        guard position == nil else { return }
        position = frame
        pendingInput = 0
        handsOverAt = nil
    }

    /// Stops clicking; a click sounding rings out.
    mutating func stop() {
        position = nil
        handsOverAt = nil
    }

    /// Play was pressed: how many output frames the song, played from
    /// `songFrame` after `rest` source frames of a loop's rest, waits for
    /// its own click's first to land on the next click here in the same
    /// place in a bar, which clicks on until then. Less than a bar past
    /// the rest, or a beat in a long bar; none, and stopped, with too few
    /// beats to count on.
    mutating func handOver(
        toSongAt songFrame: Int, after rest: Int, control: PlaybackControl
    ) -> Int {
        let grid = control.clickGrid
        guard let position, let songs = click.click(atOrAfter: songFrame, grid: grid),
            let landing = landing(
                atOrAfter: position + rest + songs.frame - songFrame, inBarPlaceOf: songs.number,
                control: control)
        else {
            stop()
            return 0
        }
        handsOverAt = landing
        songLead = songs.frame - songFrame
        return framesToSong(speed: control.speed) ?? 0
    }

    /// While the song waits after Play, how many output frames it waits
    /// on at `speed` for its first click to land on the click here: asked
    /// each block, so a speed changed meanwhile moves both alike; nil once
    /// handed over.
    func framesToSong(speed: Double) -> Int? {
        guard let position, let handsOverAt else { return nil }
        let waiting = Double(handsOverAt - position - songLead) - pendingInput
        return max(0, Int((waiting / speed).rounded()))
    }

    /// The source frame of the first click at or after `frame` in the same
    /// place in `control`'s bar as click `number`: within a bar's clicks,
    /// as each click's number is one more than the last's. In a bar longer
    /// than ``longestBarWaited`` as heard, the first click: a wait of up to
    /// a bar would be long.
    private func landing(
        atOrAfter frame: Int, inBarPlaceOf number: Int, control: PlaybackControl
    ) -> Int? {
        let bar = max(control.beatsPerBar, 1)
        var next = click.click(atOrAfter: frame, grid: control.clickGrid)
        if let first = next,
            let second = click.click(atOrAfter: first.frame + 1, grid: control.clickGrid)
        {
            let barSeconds = Double((second.frame - first.frame) * bar) / control.speed / sampleRate
            if barSeconds > Self.longestBarWaited { return first.frame }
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

    /// Adds the clicks due in the next `frames` to `destination`, at
    /// `control`'s speed, grid, accent and volume.
    mutating func render(
        into destination: StereoDestination, frames: Int, control: PlaybackControl
    ) {
        if let start = position {
            pendingInput += Double(frames) * control.speed
            let input = Int(pendingInput)
            pendingInput -= Double(input)
            let end = min(start + input, handsOverAt ?? .max)
            if end > start {
                click.schedule(
                    source: start..<end, inputOffset: 0,
                    block: SongClick.Block(inputFrames: input, outputFrames: frames), delay: 0,
                    control: control)
            }
            if let handsOverAt, start + input >= handsOverAt {
                stop()
            } else {
                position = start + input
            }
        }
        guard click.isSounding else { return }
        click.render(into: destination, frames: frames, volume: control.clickVolume)
    }
}
