import Audio

/// A request to jump to a frame. The renderer applies each generation once, so
/// the same control can be handed to it on every block.
public struct SeekRequest: Equatable, Sendable {
    /// The frame to jump to.
    public let frame: Int
    /// Increases with every new request.
    public let generation: Int
    /// Clicks to count in with before the song plays from `frame`, once
    /// it plays; nil plays it at once.
    public let countIn: CountIn?

    /// A request to jump to `frame`, numbered `generation`, counting in
    /// with `countIn` first.
    public init(frame: Int, generation: Int, countIn: CountIn? = nil) {
        self.frame = frame
        self.generation = generation
        self.countIn = countIn
    }
}

/// Everything the user controls, as one value the main thread publishes and
/// the render thread reads at the start of each block.
public struct PlaybackControl: Equatable, Sendable {
    /// Whether audio plays.
    public var isPlaying = false
    /// 1 is as recorded; 0.5 is half speed. Pitch does not follow.
    public var speed = 1.0
    /// Pitch shift, including any tuning correction.
    public var transpose = Semitones(0)
    /// The stems' fader strips.
    public var mix = MixSettings()
    /// The looped range in frames, if any.
    public var loop: Range<Int>? {
        didSet { if loop != oldValue { passesGeneration += 1 } }
    }
    /// The latest jump request, if any.
    public var seek: SeekRequest?
    /// Frames of rest after each pass of the loop, before it plays again.
    public var loopRest = 0
    /// Stop after the loop has played this many times; nil loops forever.
    public var stopAfterPasses: Int? {
        didSet { if stopAfterPasses != oldValue { passesGeneration += 1 } }
    }
    /// Increases with every change of ``loop`` or ``stopAfterPasses``, each
    /// of which lets a loop that played its times play on: the renderer
    /// says which it has taken up, as it does a seek's generation.
    public private(set) var passesGeneration = 0
    /// The song's own click, following its beats: 0 is off, 1 full.
    public var clickVolume: Float = 0
    /// Whether the song's click plays on while it is paused, at
    /// ``clickVolume``: its beats from where it stands, at ``speed``, as if
    /// it played on unheard. At Play the song waits, less than a bar, so
    /// its own click's first lands on the next of these in the same place
    /// in a bar, and carries on.
    public var isClickPlayedOn = false
    /// How loud the takes play along: 0 is off.
    public var takeVolume: Float = 1
    /// Beats in a bar, for which click is accented; the first click played
    /// is taken as a bar's first, unless ``accentOffset`` moves it.
    public var beatsPerBar = 4
    /// How many clicks after the first played a bar's first falls,
    /// wrapping at ``beatsPerBar``: 1 accents the second click, and every
    /// `beatsPerBar`th after it.
    public var accentOffset = 0
    /// Which of the beats found the click plays, and from which.
    public var clickGrid = ClickGrid.asFound
    /// The register to hear on its own, or nil for the whole song.
    public var focus: FocusBand?

    /// Paused at normal speed and pitch, everything audible, no loop.
    public init() {}
}
