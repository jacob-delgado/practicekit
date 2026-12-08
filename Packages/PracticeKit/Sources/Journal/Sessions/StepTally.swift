import Foundation

/// What one step of a session came to, as the journal and a report say
/// it: its reps after the cold run, the tempos its clean reps were played
/// at, and the minutes of chord changes timed while it was open.
public struct StepTally: Codable, Equatable, Sendable {
    /// A timed minute of one chord change: the change ("G→C") and the
    /// clean changes made in it.
    public struct Changes: Codable, Equatable, Sendable {
        /// The change, as "G→C".
        public let change: String
        /// Clean changes in the minute.
        public let count: Int

        /// `count` clean changes of `change` in a minute.
        public init(change: String, count: Int) {
            self.change = change
            self.count = count
        }
    }

    /// Clean reps.
    public let clean: Int
    /// Missed reps.
    public let missed: Int
    /// The slowest and fastest tempo of the clean reps; nil when none had
    /// a tempo.
    public let cleanTempos: ClosedRange<Int>?
    /// The minutes of changes, in the order they were timed.
    public let changes: [Changes]

    /// `clean` and `missed` reps, the clean ones at `cleanTempos`, and
    /// `changes`.
    public init(
        clean: Int, missed: Int, cleanTempos: ClosedRange<Int>? = nil, changes: [Changes] = []
    ) {
        self.clean = clean
        self.missed = missed
        self.cleanTempos = cleanTempos
        self.changes = changes
    }

    /// "4 clean at 80–88 BPM, 1 missed; G→C: 18 then 21 in a minute"; nil
    /// when nothing was played or timed.
    public var line: String? {
        var parts: [String] = []
        if clean + missed > 0 {
            parts.append("\(clean) clean\(tempoText), \(missed) missed")
        }
        parts += changeLines
        return parts.isEmpty ? nil : parts.joined(separator: "; ")
    }

    private var tempoText: String {
        guard let cleanTempos else { return "" }
        let (slowest, fastest) = (cleanTempos.lowerBound, cleanTempos.upperBound)
        return slowest == fastest ? " at \(fastest) BPM" : " at \(slowest)–\(fastest) BPM"
    }

    /// One line a change, its minutes in the order they were timed: "G→C:
    /// 18 then 21 in a minute".
    public var changeLines: [String] {
        var order: [String] = []
        var counts: [String: [Int]] = [:]
        for minute in changes {
            if counts[minute.change] == nil { order.append(minute.change) }
            counts[minute.change, default: []].append(minute.count)
        }
        return order.map { change in
            let minutes = counts[change, default: []].map(String.init).joined(separator: " then ")
            return "\(change): \(minutes) in a minute"
        }
    }
}

extension Journal {
    /// What `step` came to: its reps after the cold run, and, for a chord
    /// changes step, the minutes of changes its person timed between
    /// entering it and last leaving it (or the session's end), less those
    /// timed while a later chord changes step was open.
    public func tally(of step: SessionStep) throws -> StepTally {
        let reps = step.orderedReps.filter { !$0.isColdRun }
        let tempos = reps.filter(\.isClean).compactMap(\.tempoBPM)
        let cleanTempos = tempos.min().flatMap { slowest in tempos.max().map { slowest...$0 } }
        var changes: [StepTally.Changes] = []
        if step.timesChanges, let person = step.session?.person, let start = step.startedAt,
            let end = step.endedAt ?? step.session?.endedAt, end > start
        {
            let later = step.laterChordStepWindows
            changes = try changeHistory(for: person, in: DateInterval(start: start, end: end))
                .filter { minute in !later.contains { $0.contains(minute.at) } }
                .map { StepTally.Changes(change: $0.change, count: $0.count) }
        }
        return StepTally(
            clean: reps.filter(\.isClean).count, missed: reps.filter { !$0.isClean }.count,
            cleanTempos: cleanTempos, changes: changes)
    }
}

extension SessionStep {
    /// Whether minutes of chord changes are timed in it: only the chord
    /// changes step (`StepKind.chordChanges`) times them. Counting by time
    /// alone, a step returned to would also claim the minutes timed in the
    /// steps between its first entry and its last exit.
    fileprivate var timesChanges: Bool { kind == "chordChanges" }

    /// When the session's chord changes steps started after this one were
    /// open. A long session has one in each stretch; returned to, this
    /// step's time spans a later one's, and a minute timed in the later
    /// step is that step's alone.
    fileprivate var laterChordStepWindows: [DateInterval] {
        guard let session, let start = startedAt else { return [] }
        return session.orderedSteps.compactMap { other in
            guard other.timesChanges, let otherStart = other.startedAt, otherStart > start,
                let otherEnd = other.endedAt ?? session.endedAt, otherEnd > otherStart
            else { return nil }
            return DateInterval(start: otherStart, end: otherEnd)
        }
    }
}
