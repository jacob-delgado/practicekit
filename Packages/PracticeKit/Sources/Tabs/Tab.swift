import Foundation

/// A guitar or bass part as tab: its tuning, and bar by bar the string and
/// fret of each note and when it's played. Times are in quarter notes;
/// strings count from the lowest, 0.
public struct Tab: Equatable, Sendable {
    /// One note: a fret on a string.
    public struct Note: Equatable, Sendable {
        /// The string, 0 the lowest.
        public var string: Int
        /// The fret, 0 open.
        public var fret: Int
        /// Quarter notes from the bar's start.
        public var start: Double
        /// How long, in quarter notes.
        public var length: Double
        /// Whether it continues a tied note rather than being played again.
        public var isTied: Bool

        /// A note at `fret` on `string`, from `start` for `length`.
        public init(string: Int, fret: Int, start: Double, length: Double, isTied: Bool = false) {
            self.string = string
            self.fret = fret
            self.start = start
            self.length = length
            self.isTied = isTied
        }
    }

    /// One bar as written.
    public struct Bar: Equatable, Sendable {
        /// The time signature: beats, and the note that gets one (4 for a
        /// quarter).
        public var beats: Int
        /// The note that gets a beat.
        public var beatUnit: Int
        /// The notes, by start.
        public var notes: [Note]
        /// Whether a repeat starts here.
        public var startsRepeat: Bool
        /// How many times the repeat ending here is played, if one does.
        public var endsRepeat: Int?
        /// The passes this bar is played on, when it's under a first or
        /// second ending.
        public var endings: Set<Int>

        /// A bar of `beats`/`beatUnit`.
        public init(
            beats: Int = 4, beatUnit: Int = 4, notes: [Note] = [], startsRepeat: Bool = false,
            endsRepeat: Int? = nil, endings: Set<Int> = []
        ) {
            self.beats = beats
            self.beatUnit = beatUnit
            self.notes = notes
            self.startsRepeat = startsRepeat
            self.endsRepeat = endsRepeat
            self.endings = endings
        }

        /// Its length in quarter notes: 4 for 4/4, 3 for 6/8.
        public var length: Double {
            Double(beats) * 4 / Double(max(beatUnit, 1))
        }
    }

    /// The song's title.
    public var title: String
    /// The part's name: "Lead Guitar".
    public var part: String
    /// Each string's pitch as a MIDI note, lowest first: 40 45 50 55 59 64.
    public var tuning: [Int]
    /// Quarter notes a minute at the start.
    public var tempo: Double
    /// The bars as written.
    public var bars: [Bar]

    /// A tab of `bars`.
    public init(title: String, part: String, tuning: [Int], tempo: Double, bars: [Bar]) {
        self.title = title
        self.part = part
        self.tuning = tuning
        self.tempo = tempo
        self.bars = bars
    }

    /// The time signatures' beat notes read: a whole note to a 64th.
    static let beatUnits: Set<Int> = [1, 2, 4, 8, 16, 32, 64]

    /// A tempo, in quarter notes a minute, when it's one a song could have.
    static func plausibleTempo(_ tempo: Double) -> Double? {
        tempo.isFinite && (10...1_000).contains(tempo) ? tempo : nil
    }

    /// Standard tuning, low E to high E.
    public static let standard = [40, 45, 50, 55, 59, 64]

    /// A standard tuning of `strings` strings, lowest first: six as on a
    /// guitar, fewer from the low E up, more adding lower strings a fourth
    /// apart (a 7-string's low B, then F♯).
    public static func standard(strings: Int) -> [Int] {
        guard strings > standard.count else { return Array(standard.prefix(max(strings, 0))) }
        let lower = (1...(strings - standard.count)).map { standard[0] - 5 * $0 }
        return lower.reversed() + standard
    }

    /// Without any note on a string the tuning doesn't have.
    func keepingPlayableNotes() -> Tab {
        var tab = self
        for index in tab.bars.indices {
            tab.bars[index].notes.removeAll { !tuning.indices.contains($0.string) }
        }
        return tab
    }

    /// The bars in the order they're played, repeats and first and second
    /// endings taken: indexes into ``bars``. Codas and signs aren't
    /// followed.
    public var playedBars: [Int] {
        var order: [Int] = []
        var index = 0
        var repeatStart = 0
        var pass = 1
        var leavingEndings = false
        while index < bars.count, order.count < bars.count * 16 {
            let bar = bars[index]
            if bar.startsRepeat, index != repeatStart || pass == 1 {
                if index != repeatStart { pass = 1 }
                repeatStart = index
            }
            if !bar.endings.isEmpty, !bar.endings.contains(pass) {
                if bar.endsRepeat != nil { leavingEndings = true }
                index += 1
                continue
            }
            if bar.endings.isEmpty, leavingEndings {
                pass = 1
                leavingEndings = false
                repeatStart = index
            }
            order.append(index)
            if let times = bar.endsRepeat {
                if pass < times {
                    pass += 1
                    index = repeatStart
                    continue
                }
                if bar.endings.isEmpty {
                    pass = 1
                    repeatStart = index + 1
                } else {
                    leavingEndings = true
                }
            }
            index += 1
        }
        return order
    }
}

/// How much one file may hold: far more than any song (a few hundred bars
/// and a few thousand notes), far less than would exhaust memory. Readers
/// draw on it as they read; a file that runs out is refused.
final class TabBudget {
    private var bars = 10_000
    private var notes = 200_000
    private var steps = 2_000_000

    /// Spends one bar.
    func takeBar() throws {
        bars -= 1
        if bars < 0 { throw TabFile.Failure.tooLarge }
    }

    /// Spends `count` notes.
    func takeNotes(_ count: Int = 1) throws {
        notes -= count
        if notes < 0 { throw TabFile.Failure.tooLarge }
    }

    /// Spends one step of reading: a beat or a note looked at, kept or not.
    func takeStep() throws {
        steps -= 1
        if steps < 0 { throw TabFile.Failure.tooLarge }
    }
}
