import Audio

/// A request to jump to a frame. The renderer applies each generation once, so
/// the same control can be handed to it on every block.
public struct SeekRequest: Equatable, Sendable {
    /// The frame to jump to.
    public let frame: Int
    /// Increases with every new request.
    public let generation: Int

    /// A request to jump to `frame`, numbered `generation`.
    public init(frame: Int, generation: Int) {
        self.frame = frame
        self.generation = generation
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
    public var loop: Range<Int>?
    /// The latest jump request, if any.
    public var seek: SeekRequest?
    /// Frames of rest after each pass of the loop, before it plays again.
    public var loopRest = 0
    /// Stop after the loop has played this many times; nil loops forever.
    public var stopAfterPasses: Int?
    /// The song's own click, following its beats: 0 is off, 1 full.
    public var clickVolume: Float = 0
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
