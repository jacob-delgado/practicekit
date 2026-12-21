/// A song's lyrics, each line with the time it is sung, or plain lines when
/// nothing gives their times. The journal keeps them, the same for
/// everyone.
public struct SongLyrics: Equatable, Sendable {
    /// One line of the lyrics.
    public struct Line: Equatable, Sendable {
        /// Seconds into the song when it is sung; nil when not known.
        public var time: Double?
        /// The words; empty for a gap between verses.
        public var text: String

        /// A line sung at `time`.
        public init(time: Double?, text: String) {
            self.time = time
            self.text = text
        }
    }

    /// The lines, in the order they are sung.
    public var lines: [Line]

    /// Lyrics of `lines`.
    public init(lines: [Line]) {
        self.lines = lines
    }

    /// Whether every line has a time, so the lyrics can follow the song.
    public var isTimed: Bool {
        !lines.isEmpty && lines.allSatisfy { $0.time != nil }
    }

    /// The line being sung at `time`: the last one that has started. Nil
    /// before the first, or when the lyrics aren't timed.
    public func lineIndex(at time: Double) -> Int? {
        guard isTimed else { return nil }
        return lines.lastIndex { ($0.time ?? .infinity) <= time }
    }
}
