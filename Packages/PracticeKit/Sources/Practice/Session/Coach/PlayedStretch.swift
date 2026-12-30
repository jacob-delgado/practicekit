import PracticeVocabulary

/// What of its song a run is played over, as a coach tells one stretch of
/// runs from the next: runs in a row are back to back over the same.
public enum PlayedStretch: Equatable, Sendable {
    /// The whole song, no loop.
    case wholeSong
    /// The section with identity `id`, called `name`, looped over `loop`,
    /// in seconds of the song.
    case section(id: SectionID, name: String, loop: ClosedRange<Double>)
    /// A loop over `passage` that isn't a section.
    case loop(LoopedPassage)

    /// Whether a run over this goes on from a run over `earlier`: the
    /// whole song again, the same section, renamed or not, or a loop over
    /// the same passage.
    public func continues(_ earlier: PlayedStretch) -> Bool {
        switch (self, earlier) {
        case (.wholeSong, .wholeSong): true
        case (.section(let id, _, _), .section(let earlierID, _, _)): id == earlierID
        case (.loop(let passage), .loop(let earlierPassage)): passage.isSame(as: earlierPassage)
        default: false
        }
    }

    /// Whether this is `earlier`, a plain loop, saved as a section: a
    /// section looped over the very same seconds.
    public func isSaved(from earlier: PlayedStretch) -> Bool {
        guard case .section(_, _, let loop) = self, case .loop(let passage) = earlier else {
            return false
        }
        return loop == passage.seconds
    }
}

/// A loop's passage of a song: its seconds, and how far an edge can move
/// with the loop still over the same passage.
public struct LoopedPassage: Equatable, Sendable {
    /// Where the loop starts and ends, in seconds of the song.
    public let seconds: ClosedRange<Double>
    /// Seconds an edge can move, less than which the passage is the same:
    /// a bar, so a loop nudged by a beat is, and one moved a bar along
    /// isn't.
    public let leeway: Double

    /// The loop over `seconds`, the same passage within `leeway`.
    public init(seconds: ClosedRange<Double>, leeway: Double) {
        self.seconds = seconds
        self.leeway = leeway
    }

    /// Whether `other` is the same passage: each edge moved less than the
    /// leeway.
    func isSame(as other: LoopedPassage) -> Bool {
        abs(seconds.lowerBound - other.seconds.lowerBound) < leeway
            && abs(seconds.upperBound - other.seconds.upperBound) < leeway
    }
}
