/// The major scale lesson's figure (docs/design.md, *Lessons*): the scale
/// up the low E string from the open string, E major, each note numbered
/// from home, and the step from each to the next, so W-W-H-W-W-W-H shows
/// as frets.
public enum MajorScaleSteps {
    /// A note of the scale on the string.
    public struct Note: Hashable, Sendable {
        /// Its fret, 0 the open string.
        public let fret: Int
        /// Its number from home: 1, to 8, home again.
        public let number: Int
    }

    /// A step from one note to the next.
    public enum Step: String, Hashable, Sendable {
        /// Two frets.
        case whole = "W"
        /// One fret.
        case half = "H"
    }

    /// The scale's notes on the low E string, open E to fret 12.
    public static let onTheLowE: [Note] = (ScaleType.major.intervals + [12]).enumerated().map {
        Note(fret: $1, number: $0 + 1)
    }

    /// The step from each note to the next, seven of them.
    public static let steps: [Step] = zip(onTheLowE, onTheLowE.dropFirst()).map {
        $1.fret - $0.fret == 1 ? .half : .whole
    }
}
