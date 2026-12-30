import PracticeVocabulary

/// Setting a loop with Set Loop Start ([) and Set Loop End (]): nothing,
/// a start waiting for its end, a loop, or a part's loop. One value, so a
/// start can never sit inside a different loop, and a loop changed is no
/// longer the part's.
public enum LoopMarker: Equatable, Sendable {
    /// No loop and no start marked.
    case none
    /// A start marked at this many seconds, waiting for an end.
    case startMarked(Double)
    /// Looping this range of seconds.
    case looping(ClosedRange<Double>)
    /// Looping this range of seconds for the section `part`, from a bar
    /// before it to a bar after, as a session step loops the part it
    /// works on. The loop is the part's though its lead-in and landing
    /// bars pass through the sections either side, and though another
    /// part's loop can be the same, as two one-bar parts at the song's
    /// start or end have. Any other change makes it a plain loop.
    case loopingPart(ClosedRange<Double>, part: SongSection.ID)

    /// The looped range, if looping.
    public var range: ClosedRange<Double>? {
        switch self {
        case .none, .startMarked: nil
        case .looping(let range), .loopingPart(let range, _): range
        }
    }

    /// The start marked, in seconds, while it waits for an end.
    public var markedStart: Double? {
        if case .startMarked(let start) = self { start } else { nil }
    }

    /// Marks the start at `seconds`: while looping, the loop starts there if
    /// that is before its end; otherwise the start waits for an end.
    public mutating func markStart(at seconds: Double) {
        if let range, seconds < range.upperBound {
            self = .looping(seconds...range.upperBound)
        } else {
            self = .startMarked(seconds)
        }
    }

    /// An end refused for not coming after the loop's start.
    public struct EndNotAfterStart: Error, Equatable, Sendable {
        /// The start it has to come after, in seconds.
        public let start: Double

        /// An end refused for not coming after `start`.
        public init(start: Double) {
            self.start = start
        }
    }

    /// Marks the end at `seconds` and returns the loop's start: the marked
    /// start, the current loop's start, or the beginning of the song.
    /// Throws, changing nothing, when the end would not come after it.
    @discardableResult
    public mutating func markEnd(at seconds: Double) throws(EndNotAfterStart) -> Double {
        let start: Double =
            switch self {
            case .none: 0
            case .startMarked(let start): start
            case .looping(let range), .loopingPart(let range, _): range.lowerBound
            }
        guard seconds > start else { throw EndNotAfterStart(start: start) }
        self = .looping(start...seconds)
        return start
    }

    /// Loops `range`, or stops looping when nil.
    public mutating func set(_ range: ClosedRange<Double>?) {
        self = range.map(LoopMarker.looping) ?? .none
    }

    /// The section of `sections` playing at `seconds`: inside a loop
    /// over a section, that section all through the loop, through its
    /// lead-in and landing bars and through a part marked inside it (a
    /// part's loop, the part; another, the section it holds whole to
    /// within `leeway` seconds past each edge, a bar,
    /// ``sectionLooped(in:leeway:)``); anywhere else, the one there
    /// (``SongSections/section(at:)``).
    public func section(
        playingAt seconds: Double, in sections: SongSections, leeway: Double
    ) -> SongSection? {
        if let range, range.contains(seconds),
            let looped = sectionLooped(in: sections, leeway: leeway)
        {
            return looped
        }
        return sections.section(at: seconds)
    }

    /// The section of `sections` the loop is over, whose runs it plays:
    /// a part's loop, the part, while the song still has it; any other,
    /// the one it spans within `leeway` past each edge
    /// (``SongSections/section(spanning:leeway:)``); none without a loop.
    public func sectionLooped(in sections: SongSections, leeway: Double) -> SongSection? {
        switch self {
        case .none, .startMarked: nil
        case .looping(let range): sections.section(spanning: range, leeway: leeway)
        case .loopingPart(_, let part): sections.all.first { $0.id == part }
        }
    }

    /// Whether it is the loop set over the part `part` and not changed
    /// since: a step's set-up asks this rather than compare seconds, as
    /// the part's bar before and after may be measured again once its
    /// beats are found.
    public func loops(part: SectionID) -> Bool {
        if case .loopingPart(_, let looped) = self { looped == part } else { false }
    }

    /// A loop's two edges.
    public enum Edge: Sendable {
        case start, end
    }

    /// The shortest loop a nudge leaves, in seconds.
    public static let shortest = 0.1

    /// Moves `edge` of the loop by `seconds` (earlier when negative), kept
    /// inside a song `songLength` long and never shorter than ``shortest``.
    /// Nothing happens without a loop.
    public mutating func nudge(_ edge: Edge, by seconds: Double, songLength: Double) {
        guard let range else { return }
        switch edge {
        case .start:
            let start = min(max(0, range.lowerBound + seconds), range.upperBound - Self.shortest)
            self = .looping(max(0, start)...range.upperBound)
        case .end:
            let end = max(
                min(songLength, range.upperBound + seconds), range.lowerBound + Self.shortest)
            self = .looping(range.lowerBound...end)
        }
    }
}
