import Audio

/// The song's click played on while the song is paused, in the song's own
/// callback: its beats from where it stands, at the speed it plays, as if
/// it played on unheard. Play starts the song so its own click's first
/// lands on the next of these, which play on until then: one steady click
/// throughout, never a gap or a click twice, and a change of speed while
/// paused followed at once. Never allocates while rendering.
struct ClickPreview {
    private var click: SongClick
    /// The song frame the next block's clicks are counted from, as if the
    /// song played on; nil while it doesn't click.
    private var position: Int?
    /// Song frames due but not yet counted, a block's speed being
    /// fractional.
    private var pendingInput = 0.0
    /// After Play, the song frame whose click is the song's own: it clicks
    /// up to there, then ends.
    private var handsOverAt: Int?

    init(sampleRate: Double) {
        click = SongClick(sampleRate: sampleRate)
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
    /// `songFrame`, waits for its own click's first to land on the next
    /// click here, which clicks on until then. Less than a beat; none, and
    /// stopped, when either runs out of beats.
    mutating func handOver(toSongAt songFrame: Int, control: PlaybackControl) -> Int {
        let grid = control.clickGrid
        guard let position, let songs = click.clickFrame(atOrAfter: songFrame, grid: grid),
            let landing = click.clickFrame(atOrAfter: position + songs - songFrame, grid: grid)
        else {
            stop()
            return 0
        }
        handsOverAt = landing
        let waiting = Double(landing - position - (songs - songFrame)) - pendingInput
        return max(0, Int((waiting / control.speed).rounded()))
    }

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
