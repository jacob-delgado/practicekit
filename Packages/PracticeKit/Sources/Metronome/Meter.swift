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

    /// How musicians group the beats of an odd meter, each group's first
    /// beat accented: 7/8 as 2+2+3, 3+2+2 or 2+3+2, and 5/4 as 3+2 or
    /// 2+3. None for a meter felt in even beats.
    public var groupings: [BeatGrouping] {
        switch (beats, noteValue) {
        case (7, 8): [BeatGrouping([2, 2, 3]), BeatGrouping([3, 2, 2]), BeatGrouping([2, 3, 2])]
        case (5, 4): [BeatGrouping([3, 2]), BeatGrouping([2, 3])]
        default: []
        }
    }
}

/// A bar's beats in groups of two and three, as an odd meter is felt.
public struct BeatGrouping: Hashable, Sendable {
    /// The beats in each group, in order: [2, 2, 3] is 7/8 as 2+2+3.
    public let groups: [Int]

    /// Beats grouped as `groups` says; only a meter's own groupings are
    /// offered (``Meter/groupings``), so none adds up to the wrong bar.
    init(_ groups: [Int]) {
        self.groups = groups
    }

    /// As musicians write it: "2+2+3".
    public var name: String { groups.map(String.init).joined(separator: "+") }

    /// Whether beat `beat` (from 0) starts a group.
    func startsGroup(_ beat: Int) -> Bool {
        groups.indices.map { groups[..<$0].reduce(0, +) }.contains(beat)
    }
}
