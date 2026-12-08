import Foundation

/// What one step of a session came to, as the journal and a report say
/// it: a song step's first run, its reps after the cold run, the tempos
/// its clean reps were played at, and the minutes of chord changes timed
/// while it was open.
public struct StepTally: Codable, Equatable, Sendable {
    /// How a song step's first run went: the day's cold run, or a later
    /// sitting's first run, which counts as an ordinary rep.
    public struct FirstRun: Codable, Equatable, Sendable {
        /// Whether it was the day's cold run of the song.
        public let isDaysColdRun: Bool
        /// Whether it was clean.
        public let isClean: Bool

        /// The day's cold run when `isDaysColdRun`, else a later sitting's
        /// first run; clean or not.
        public init(isDaysColdRun: Bool, isClean: Bool) {
            self.isDaysColdRun = isDaysColdRun
            self.isClean = isClean
        }
    }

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
    /// A song step's first run; nil for any other step, or a song step
    /// that had none.
    public let firstRun: FirstRun?

    /// `clean` and `missed` reps, the clean ones at `cleanTempos`,
    /// `changes`, and the `firstRun`.
    public init(
        clean: Int, missed: Int, cleanTempos: ClosedRange<Int>? = nil, changes: [Changes] = [],
        firstRun: FirstRun? = nil
    ) {
        self.clean = clean
        self.missed = missed
        self.cleanTempos = cleanTempos
        self.changes = changes
        self.firstRun = firstRun
    }

    /// "cold run clean; 4 clean at 80–88 BPM, 1 missed; G→C: 18 then 21 in
    /// a minute"; nil when nothing was played or timed.
    public var line: String? {
        var parts: [String] = []
        if let firstRun {
            let run = firstRun.isDaysColdRun ? "cold run" : "first run"
            parts.append("\(run) \(firstRun.isClean ? "clean" : "missed")")
        }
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
    /// What `step` came to: a song step's first run, its reps after the
    /// cold run, and, for a chord changes step, the minutes of changes its
    /// person timed between entering it and last leaving it (or the
    /// session's end), less those timed while a later chord changes step
    /// was open. `calendar` says which day a session was on.
    public func tally(of step: SessionStep, calendar: Calendar = .current) throws -> StepTally {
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
            cleanTempos: cleanTempos, changes: changes,
            firstRun: try firstRun(of: step, calendar: calendar))
    }

    /// The run a step whose coach asks for one alone leads with: the
    /// day's cold run, played in it, or else its first rep, a first run,
    /// when the day's cold run of the session's song came before it,
    /// earlier in the session or in an earlier sitting.
    private func firstRun(of step: SessionStep, calendar: Calendar) throws -> StepTally.FirstRun? {
        guard step.asksForItsFirstRun, let first = step.orderedReps.first else { return nil }
        if let cold = step.orderedReps.first(where: \.isColdRun) {
            return StepTally.FirstRun(isDaysColdRun: true, isClean: cold.isClean)
        }
        guard let session = step.session, let song = session.songPath,
            let person = session.person,
            try hasPlayedColdRun(
                ofSong: song, for: person, onDayOf: first.playedAt, calendar: calendar)
        else { return nil }
        return StepTally.FirstRun(isDaysColdRun: false, isClean: first.isClean)
    }
}

extension SessionStep {
    /// Whether minutes of chord changes are timed in it: only the chord
    /// changes step (`StepKind.chordChanges`) times them. Counting by time
    /// alone, a step returned to would also claim the minutes timed in the
    /// steps between its first entry and its last exit.
    fileprivate var timesChanges: Bool { kind == "chordChanges" }

    /// Whether its coach asks for a run alone before counting: the song and
    /// the one item, as `StepKind.startsWithColdRun` says in Practice.
    fileprivate var asksForItsFirstRun: Bool { kind == "song" || kind == "oneItem" }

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
