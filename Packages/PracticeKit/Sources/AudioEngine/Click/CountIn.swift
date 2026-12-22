import Audio
import Metronome
import PracticeVocabulary

/// Clicks counting the person in before the song plays, played in the
/// song's own callback: each click and the song's first frame land on the
/// output frame planned for them. Planned in output frames from the moment
/// playing starts, so the speed is in it already.
public struct CountIn: Equatable, Sendable {
    /// How many clicks.
    public var clicks: Int
    /// Output frames from the start to the first click.
    public var firstClick: Double
    /// Output frames from one click to the next.
    public var spacing: Double
    /// Clicks in a bar: the first click is accented, and every
    /// `beatsPerBar`th after it.
    public var beatsPerBar: Int
    /// Output frames from the start to the song's first frame.
    public var songStarts: Int
    /// How loud the clicks are: 1 is full.
    public var volume: Float = 1

    /// `clicks` clicks `spacing` output frames apart from `firstClick`,
    /// a bar every `beatsPerBar`, and the song from `songStarts`.
    public init(clicks: Int, firstClick: Double, spacing: Double, beatsPerBar: Int, songStarts: Int)
    {
        self.clicks = clicks
        self.firstClick = firstClick
        self.spacing = spacing
        self.beatsPerBar = beatsPerBar
        self.songStarts = songStarts
    }

    /// `bars` bars counting in to the song played from `start` seconds, on
    /// the grid of the song's `clicks`: the last a click before the first
    /// at or after `start`, the first on a bar's first beat of `bar`, so a
    /// pickup before the song's first bar is counted as the end of the
    /// last. A song second lasts `outputFramesPerSecond` output frames.
    /// The clicks are as loud as the song's own `click` is set, on or
    /// off. Nil without two clicks after `start` to time it by.
    public init?(
        bars: Int, before clicks: [ClickGrid.Click], of bar: ClickBar, from start: Double,
        outputFramesPerSecond: Double, loudAs click: SongClickSetting
    ) {
        let ahead = clicks.drop { $0.seconds < start }
        guard let first = ahead.first, ahead.count >= 2 else { return nil }
        let gaps = min(bars * bar.beats, ahead.count - 1)
        let seconds = (ahead[ahead.startIndex + gaps].seconds - first.seconds) / Double(gaps)
        let pickup =
            ahead.prefix(bar.beats).firstIndex { $0.startsABar(of: bar) }
            .map { $0 - ahead.startIndex } ?? 0
        let count = bars * bar.beats - pickup
        let firstSecond = first.seconds - Double(count) * seconds
        let songStarts = Int((max(0, start - firstSecond) * outputFramesPerSecond).rounded())
        self.init(
            clicks: count,
            firstClick: max(0, Double(songStarts) + (firstSecond - start) * outputFramesPerSecond),
            spacing: seconds * outputFramesPerSecond, beatsPerBar: bar.beats,
            songStarts: songStarts)
        volume = click.level
    }

    /// Whether click `index` starts a bar.
    func accents(click index: Int) -> Bool {
        index.isMultiple(of: max(beatsPerBar, 1))
    }

    /// The output frame click `index` starts on.
    func frame(ofClick index: Int) -> Int {
        Int((firstClick + Double(index) * spacing).rounded())
    }

    /// The song frame of its last click, counting in to song frame
    /// `entry` at `speed`: the beat before the song comes in, where a
    /// pickup or an early strum is played. `entry` itself with no clicks.
    public func songFrame(ofLastClickCountingInTo entry: Int, atSpeed speed: Double) -> Int {
        guard clicks > 0 else { return entry }
        let outputFramesBefore = songStarts - frame(ofClick: clicks - 1)
        return entry - Int((Double(outputFramesBefore) * speed).rounded())
    }
}

/// Plays a ``CountIn`` on the render thread: its clicks, a block at a
/// time, how long until the song, and which beat a listener hears. Kept
/// after the song comes in, until the next pause or jump, so a listener
/// behind the output still hears its last beat. Never allocates while
/// rendering.
struct CountInVoice {
    private let accent: [Float]
    private let normal: [Float]
    private var plan: CountIn?
    /// Output frames counted since playing started.
    private var clock = 0
    private var nextClick = 0
    private var voiceIsAccent = false
    private var voicePosition = Int.max

    init(sampleRate: Double) {
        let sounds = ClickSounds(sampleRate: sampleRate)
        accent = sounds.samples(of: .click, accented: true)
        normal = sounds.samples(of: .click, accented: false)
    }

    /// Counts `plan` in once playing starts, ending any count-in before.
    mutating func start(_ plan: CountIn?) {
        self.plan = plan
        clock = 0
        nextClick = 0
        voicePosition = Int.max
    }

    /// Ends a count-in begun: a pause during one plays the song at once
    /// when playing starts again. One still waiting for Play waits on.
    mutating func pause() {
        guard clock > 0 else { return }
        start(nil)
    }

    /// Output frames from now until the song plays: zero once it does.
    var framesToSong: Int {
        plan.map { max(0, $0.songStarts - clock) } ?? 0
    }

    /// The beat of its bar, from 0, a listener `framesBehind` output
    /// frames behind hears the count-in on: its last click heard, until
    /// they hear the song. Nil before its first click, once the song is
    /// heard, and with no count-in.
    func beatHeard(framesBehind: Int) -> Int? {
        guard let plan else { return nil }
        let heard = clock - framesBehind
        guard heard < plan.songStarts else { return nil }
        var click = nextClick - 1
        while click >= 0, plan.frame(ofClick: click) > heard { click -= 1 }
        guard click >= 0 else { return nil }
        return click % max(plan.beatsPerBar, 1)
    }

    /// Adds the clicks due in the next `frames` to `destination`, counting
    /// them; done once every click has sounded and the song plays.
    mutating func render(into destination: StereoDestination, frames: Int) {
        guard let plan else { return }
        guard nextClick < plan.clicks || voicePosition < max(accent.count, normal.count) else {
            clock += frames
            return
        }
        for frame in 0..<frames {
            if nextClick < plan.clicks, plan.frame(ofClick: nextClick) == clock + frame {
                voiceIsAccent = plan.accents(click: nextClick)
                voicePosition = 0
                nextClick += 1
            }
            let voice = voiceIsAccent ? accent : normal
            guard voicePosition < voice.count else { continue }
            let sample = voice[voicePosition] * plan.volume
            destination.left[frame] += sample
            destination.right[frame] += sample
            voicePosition += 1
        }
        clock += frames
    }
}
