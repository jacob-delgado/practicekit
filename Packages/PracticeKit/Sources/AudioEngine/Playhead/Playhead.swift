/// Where the song is heard, and how fast that moves.
public struct Playhead: Equatable, Sendable {
    /// The song frame heard, with its fraction.
    public var frame: Double
    /// Song frames it moves by per output frame: the speed while the song
    /// sounds, 0 while it stands still (paused, stopped, or between a loop's
    /// passes).
    public var rate: Double
    /// Times the loop had wrapped by the frame heard.
    public var completedPasses: Int

    /// Song frame `frame` heard, moving by `rate` per output frame, after
    /// `completedPasses` passes of the loop.
    public init(frame: Double, rate: Double, completedPasses: Int = 0) {
        self.frame = frame
        self.rate = rate
        self.completedPasses = completedPasses
    }
}
