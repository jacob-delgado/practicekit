/// A time signature: how many of which note make a bar.
public struct Meter: Hashable, Sendable {
    /// The top number: notes in a bar.
    public let beats: Int
    /// The bottom number: the note counted, 4 for a quarter, 8 for an eighth.
    public let noteValue: Int

    /// `beats` over `noteValue`.
    public init(beats: Int, noteValue: Int) {
        self.beats = beats
        self.noteValue = noteValue
    }

    /// The time signatures the metronome offers: 12/8 for a slow blues or
    /// ballad.
    public static let offered = [
        Meter(beats: 2, noteValue: 4), Meter(beats: 3, noteValue: 4),
        Meter(beats: 4, noteValue: 4), Meter(beats: 5, noteValue: 4),
        Meter(beats: 6, noteValue: 8), Meter(beats: 7, noteValue: 8),
        Meter(beats: 12, noteValue: 8),
    ]

    /// Whether its eighths fall in threes, each three a beat of a dotted
    /// quarter: 6/8 is felt in two, not six, and 12/8 in four.
    public var isCompound: Bool { noteValue == 8 && beats > 3 && beats.isMultiple(of: 3) }

    /// The beats counted in a bar: 2 in 6/8.
    public var countedBeats: Int { isCompound ? beats / 3 : beats }

    /// As it is written: "6/8".
    public var name: String { "\(beats)/\(noteValue)" }
}
