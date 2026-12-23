import CoreGraphics
import Foundation

/// Where a drawn fretboard puts its neck and its notes: high E at the top,
/// frets left to right, as a player looking down at the neck sees it, with
/// the strings named at the left. Drawing and clicking both ask it, so they
/// agree on where a note is.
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
    /// The strings a chord leaves unplayed, crossed left of the neck.
    public let muted: Set<Int>

    /// The layout of a board `size` big showing `frets`, with the strings
    /// in `muted` crossed.
    public init(size: CGSize, frets: ClosedRange<Int>, muted: Set<Int> = []) {
        self.size = size
        self.frets = frets
        self.muted = muted
    }

    /// Enough of the neck to show every one of `notes` with a fret or two
    /// around it: from the nut whenever they reach down to fret 5, as a
    /// chord chart starts from it, so the hand finds them from there;
    /// higher up, from two frets below the lowest, its fret numbers saying
    /// where on the neck it starts.
    public static func frets(showing notes: [FretNote]) -> ClosedRange<Int> {
        let pressed = notes.map(\.fret).filter { $0 > 0 }
        let top = max((pressed.max() ?? 0) + 1, 5)
        guard let lowest = pressed.min(), lowest > 5, !notes.contains(where: { $0.fret == 0 })
        else { return 0...top }
        let bottom = lowest - 2
        return bottom...max(top, bottom + 5)
    }

    /// Room under the neck for the fret numbers, clear of the dots.
    public var bottom: CGFloat { 44 }

    private var inset: CGFloat { 24 }

    /// Room at the far left for the strings' names.
    private var namesWidth: CGFloat { 18 }

    /// Where the strings' names are centered across, each on its string.
    public var stringNameX: CGFloat { namesWidth / 2 }

    /// Room left of the first fret line, after the names: on a board from
    /// the nut, or with a string muted, the widest open string's ring or
    /// cross with a home note's ring around it, and its gap to the neck.
    private var leading: CGFloat {
        let marksBeforeTheNeck = frets.lowerBound == 0 || !muted.isEmpty
        let widest = Self.shownRadius(notesApart: stringGap) * Self.homeRing * 2 + 10
        return namesWidth + (marksBeforeTheNeck ? max(inset, widest) : 8)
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

    /// The smallest a shown note's dot is drawn where the board has room,
    /// so the finger or degree in it, drawn about its radius high, reads.
    public static let smallestRadius: CGFloat = 8

    /// The smallest a dot's label is drawn, in points: under 10, a finger
    /// or a note's name was too small to read at a glance.
    public static let smallestLabel: CGFloat = 10

    /// The point size of a label of `characters` in a dot of `radius`:
    /// one about the dot's radius high, two a little smaller to fit, and
    /// never under ``smallestLabel``, so on the smallest dots the label
    /// fills the dot rather than shrink with it.
    public static func labelSize(characters: Int, radius: CGFloat) -> CGFloat {
        max(radius * (characters > 1 ? 0.8 : 1.1), smallestLabel)
    }

    /// A note's radius when drawn as `dot`.
    public func radius(of dot: Dot) -> CGFloat {
        let apart = min(stringGap, fretWidth)
        return switch dot {
        case .shown: Self.shownRadius(notesApart: apart)
        case .faded: apart * 0.24
        }
    }

    /// A shown dot's radius where notes are `apart` points apart: about a
    /// third of that, no smaller than ``smallestRadius``, but never so big
    /// that a home note's ring meets the next note's dot.
    private static func shownRadius(notesApart apart: CGFloat) -> CGFloat {
        min(max(apart * 0.36, smallestRadius), (apart - 1) / (homeRing + 1))
    }

    /// How far out a home note's ring is drawn, in its dot's radii: the
    /// ring marks home by its shape as well as its color.
    public static let homeRing: CGFloat = 1.35

    /// How far a drawn note reaches from its center: its dot, or the ring
    /// around a home note's, line and all.
    public func reach(of note: FretNote, as dot: Dot) -> CGFloat {
        note.isRoot ? radius(of: dot) * Self.homeRing + 0.75 : radius(of: dot)
    }

    /// Where a note is drawn: an open string just left of the nut line,
    /// with room for a home note's ring, any other in the middle of its
    /// space.
    public func center(of note: FretNote, as dot: Dot) -> CGPoint {
        let open = x(fretLine: frets.lowerBound) - radius(of: dot) * Self.homeRing - 4
        return CGPoint(x: note.fret == 0 ? open : x(space: note.fret), y: y(string: note.string))
    }

    /// An inlay dot's radius.
    public var inlayRadius: CGFloat { 4 }

    /// The frets with one inlay dot, as a guitar's neck has them.
    private static let inlayFrets: Set<Int> = [3, 5, 7, 9, 15, 17, 19, 21]
    /// The octaves, marked with two dots.
    private static let octaveFrets: Set<Int> = [12, 24]

    /// Where the neck's inlay dots go, fret by fret: one in the middle, two
    /// at an octave (between the B and G strings and between the D and A).
    /// None goes where it would touch a note drawn as `shown` or `faded`,
    /// showing beside or through the dot as if it were part of it.
    public func inlays(clearOf shown: [FretNote], faded: [FretNote]) -> [CGPoint] {
        let dots = shown.map { ($0, Dot.shown) } + faded.map { ($0, Dot.faded) }
        let gap: CGFloat = 2
        return frets.dropFirst().flatMap { fret -> [CGPoint] in
            let heights: [CGFloat] =
                if Self.octaveFrets.contains(fret) {
                    [(y(string: 2) + y(string: 3)) / 2, (y(string: 4) + y(string: 5)) / 2]
                } else if Self.inlayFrets.contains(fret) {
                    [(y(string: 1) + y(string: 6)) / 2]
                } else {
                    []
                }
            return heights.map { CGPoint(x: x(space: fret), y: $0) }
        }
        .filter { inlay in
            !dots.contains { note, dot in
                let center = center(of: note, as: dot)
                return hypot(center.x - inlay.x, center.y - inlay.y)
                    < reach(of: note, as: dot) + inlayRadius + gap
            }
        }
    }

    /// Where a muted string's cross goes: where its open ring would.
    public func mutedMark(on string: Int) -> CGPoint {
        center(of: FretNote(string: string, fret: 0, finger: nil), as: .shown)
    }

    /// The note nearest `point`, among those drawn, if a click there is
    /// close to one: measured from where each is drawn.
    public func note(at point: CGPoint, shown: [FretNote], faded: [FretNote]) -> FretNote? {
        let candidates = (shown.map { ($0, Dot.shown) } + faded.map { ($0, Dot.faded) })
            .filter { frets.contains($0.0.fret) }
        func distance(_ candidate: (note: FretNote, dot: Dot)) -> CGFloat {
            let center = center(of: candidate.note, as: candidate.dot)
            return hypot(center.x - point.x, center.y - point.y)
        }
        guard let nearest = candidates.min(by: { distance($0) < distance($1) }),
            distance(nearest) < min(fretWidth, stringGap) * 0.6
        else { return nil }
        return nearest.0
    }
}
