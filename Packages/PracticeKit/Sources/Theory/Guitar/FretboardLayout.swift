import Foundation

/// Where a drawn fretboard puts its neck and its notes: high E at the top,
/// frets left to right, as a player looking down at the neck sees it.
/// Drawing and clicking both ask it, so they agree on where a note is.
public struct FretboardLayout: Sendable {
    /// How a note is drawn: full size, or smaller and faded for reference.
    public enum Dot: Sendable {
        case shown
        case faded
    }

    /// The board's size.
    public let size: CGSize
    /// The frets drawn; the first is the fret line left of the first space.
    public let frets: ClosedRange<Int>

    /// The layout of a board `size` big showing `frets`.
    public init(size: CGSize, frets: ClosedRange<Int>) {
        self.size = size
        self.frets = frets
    }

    /// Room under the neck for the fret numbers, clear of the dots.
    public var bottom: CGFloat { 44 }

    private var inset: CGFloat { 24 }

    /// Room left of the first fret line: on a board from the nut, the
    /// widest open string's ring (a dot's radius is at most 0.36 of a
    /// string gap) and its gap to the nut.
    private var leading: CGFloat {
        frets.lowerBound == 0 ? max(inset, stringGap * 0.72 + 8) : inset
    }

    private var fretWidth: CGFloat {
        (size.width - leading - inset) / CGFloat(max(frets.count - 1, 1))
    }

    private var stringGap: CGFloat { (size.height - inset - bottom) / 5 }

    /// Where the line of `fret` crosses the neck.
    public func x(fretLine fret: Int) -> CGFloat {
        leading + CGFloat(fret - frets.lowerBound) * fretWidth
    }

    /// The middle of the space behind `fret`, where a finger goes.
    public func x(space fret: Int) -> CGFloat { x(fretLine: fret) - fretWidth / 2 }

    /// Where `string` runs along the neck; string 1 is the high E.
    public func y(string: Int) -> CGFloat { inset + CGFloat(string - 1) * stringGap }

    /// A note's radius when drawn as `dot`.
    public func radius(of dot: Dot) -> CGFloat {
        switch dot {
        case .shown: min(stringGap, fretWidth) * 0.36
        case .faded: min(stringGap, fretWidth) * 0.24
        }
    }

    /// Where a note is drawn: an open string just left of the nut line,
    /// any other in the middle of its space.
    public func center(of note: FretNote, as dot: Dot) -> CGPoint {
        let x =
            note.fret == 0
            ? x(fretLine: frets.lowerBound) - radius(of: dot) - 4 : x(space: note.fret)
        return CGPoint(x: x, y: y(string: note.string))
    }

    /// The note nearest `point`, among those drawn, if a click there is
    /// close to one.
    public func note(at point: CGPoint, shown: [FretNote], faded: [FretNote]) -> FretNote? {
        let candidates = (shown + faded).filter { frets.contains($0.fret) }
        func center(_ note: FretNote) -> CGPoint {
            let x =
                note.fret == 0
                ? x(fretLine: frets.lowerBound) - 10 : x(space: note.fret)
            return CGPoint(x: x, y: y(string: note.string))
        }
        func distance(_ note: FretNote) -> CGFloat {
            let center = center(note)
            return hypot(center.x - point.x, center.y - point.y)
        }
        guard let nearest = candidates.min(by: { distance($0) < distance($1) }),
            distance(nearest) < min(fretWidth, stringGap) * 0.6
        else { return nil }
        return nearest
    }
}
