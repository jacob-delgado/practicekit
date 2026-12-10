import Audio
import Metronome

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

    /// Whether click `index` starts a bar.
    func accents(click index: Int) -> Bool {
        index.isMultiple(of: max(beatsPerBar, 1))
    }

    /// The output frame click `index` starts on.
    func frame(ofClick index: Int) -> Int {
        Int((firstClick + Double(index) * spacing).rounded())
    }
}

/// Plays a ``CountIn`` on the render thread: its clicks, a block at a
/// time, and how long until the song. Never allocates while rendering.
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

    /// Adds the clicks due in the next `frames` to `destination`, counting
    /// them; done once every click has sounded and the song plays.
    mutating func render(into destination: StereoDestination, frames: Int) {
        guard let plan else { return }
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
        if nextClick == plan.clicks, voicePosition >= max(accent.count, normal.count),
            clock >= plan.songStarts
        {
            self.plan = nil
        }
    }
}
