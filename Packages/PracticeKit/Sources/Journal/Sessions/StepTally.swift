import Foundation
import PracticeVocabulary

/// What one step of a session came to, as the journal and a report say
/// it: a song step's first run, its reps after the cold run over its own
/// stretch of the song, the tempos its clean reps were played at, what
/// else of the song its reps were over, and the minutes of chord changes
/// timed while it was open.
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

    /// A review's run through its song, its first rep, said apart from
    /// the reps after it, as a song step's cold run is.
    public struct RunThrough: Codable, Equatable, Sendable {
        /// A run once more, as the run through was played, after the part
        /// it slipped in held.
        public struct OnceMore: Codable, Equatable, Sendable {
            /// Whether it was clean.
            public let isClean: Bool
            /// The tempo it was played at, if known.
            public let tempoBPM: Int?

            /// A run once more, clean or not, at `tempoBPM`.
            public init(isClean: Bool, tempoBPM: Int?) {
                self.isClean = isClean
                self.tempoBPM = tempoBPM
            }
        }

        /// What it played and how it went.
        public let rating: ReviewRun.Rating
        /// The tempo it was played at, if known.
        public let tempoBPM: Int?
        /// The song's full speed, when known.
        public let fullSpeedBPM: Int?
        /// Whether the song's guitar was off.
        public let isGuitarOff: Bool
        /// The runs once more after it, in order.
        public let onceMore: [OnceMore]

        /// A run through as `rating` says, at `tempoBPM` of the song's
        /// `fullSpeedBPM`, with its guitar off or not, and played
        /// `onceMore` after.
        public init(
            _ rating: ReviewRun.Rating, tempoBPM: Int?, fullSpeedBPM: Int?, isGuitarOff: Bool,
            onceMore: [OnceMore] = []
        ) {
            self.rating = rating
            self.tempoBPM = tempoBPM
            self.fullSpeedBPM = fullSpeedBPM
            self.isGuitarOff = isGuitarOff
            self.onceMore = onceMore
        }

        /// "then once more: clean at 92 BPM", one for each run once more;
        /// nil with none.
        public var onceMoreLine: String? {
            guard !onceMore.isEmpty else { return nil }
            return onceMore.map { run in
                "then once more: " + (run.isClean ? "clean" : "miss")
                    + (run.tempoBPM.map { " at \($0) BPM" } ?? "")
            }.joined(separator: "; ")
        }

        /// "once through at full speed (92 BPM), the song's guitar off:
        /// miss, kept going, slipped in the Bridge": the part it played
        /// first when one, its tempo against full speed, the guitar as a
        /// review asks it, then how it went in the buttons' words.
        public var line: String { line(sayingTempo: Self.tempo) }

        /// The line with its tempo said by `saidTempo`, from the run's
        /// tempo and the song's full speed (nil when unknown), as a
        /// session says it as it happens, with "about" while the song's
        /// tempo is estimated (Coaching's `HowPlayed.said(_:)`), which the
        /// journal doesn't keep.
        public func line(
            sayingTempo saidTempo: (_ bpm: Int, _ fullSpeedBPM: Int?) -> String
        ) -> String {
            let fullSpeed = fullSpeedBPM.flatMap { $0 > 0 ? $0 : nil }
            var played =
                (rating.part.map { "the \($0.name) " } ?? "") + "once through"
                + (tempoBPM.map { " at " + saidTempo($0, fullSpeed) } ?? "")
            if isGuitarOff {
                played += ", the song's guitar off"
            } else if rating.kind == .review {
                played += ", the song's guitar on"
            }
            return played + ": " + rated
        }

        /// "full speed (92 BPM)", "82 of 92 BPM", or "92 BPM" without a
        /// full speed.
        private static func tempo(_ bpm: Int, fullSpeedBPM fullSpeed: Int?) -> String {
            guard let fullSpeed else { return "\(bpm) BPM" }
            return bpm >= fullSpeed ? "full speed (\(fullSpeed) BPM)" : "\(bpm) of \(fullSpeed) BPM"
        }

        /// "clean", "miss", "miss, stopped, slipped in the Bridge".
        public var rated: String {
            let ended =
                switch rating.ending {
                case .clean: ["clean"]
                case .missed: ["miss"]
                case .keptGoing: ["miss", "kept going"]
                case .stopped: ["miss", "stopped"]
                }
            let slipped = rating.slippedIn.map { ["slipped in the \($0.name)"] } ?? []
            return (ended + slipped).joined(separator: ", ")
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

    /// What of the song a step's reps were over besides its own: the
    /// whole song, in a step on one part; a section; or a plain loop.
    public enum Over: Codable, Equatable, Sendable {
        /// The whole song.
        case wholeSong
        /// The section called this when played.
        case section(String)
        /// A plain loop over these seconds of the song; nil when not kept.
        case loop(ClosedRange<Double>?)
        /// The click alone, the song's tracks gone.
        case clickAlone

        /// "the whole song", "Chorus", "loop 1:02–1:08", "a loop" or "the
        /// click alone".
        var said: String {
            switch self {
            case .wholeSong: "the whole song"
            case .section(let name): name
            case .loop(let seconds?):
                "loop \(Self.clock(seconds.lowerBound))–\(Self.clock(seconds.upperBound))"
            case .loop(nil): "a loop"
            case .clickAlone: "the click alone"
            }
        }

        /// "1:02": whole seconds, as the player's clock reads them.
        private static func clock(_ seconds: Double) -> String {
            Duration.seconds(Int(max(seconds, 0))).formatted(.time(pattern: .minuteSecond))
        }
    }

    /// A step's reps over something besides its own stretch of the song,
    /// and the minutes spent on them: "loop 1:02–1:08: 5 clean at 70
    /// BPM, 1 missed, 8 min".
    public struct Passage: Codable, Equatable, Sendable {
        /// What they were over.
        public let over: Over
        /// Clean reps, and missed.
        public let clean: Int, missed: Int
        /// The slowest and fastest tempo of the clean reps; nil when none
        /// had a tempo.
        public let cleanTempos: ClosedRange<Int>?
        /// Minutes from the rep before each run of them to its last.
        public let minutes: Int

        /// `clean` and `missed` reps over `over`, the clean at
        /// `cleanTempos`, in `minutes`.
        public init(
            over: Over, clean: Int, missed: Int, cleanTempos: ClosedRange<Int>?, minutes: Int
        ) {
            self.over = over
            self.clean = clean
            self.missed = missed
            self.cleanTempos = cleanTempos
            self.minutes = minutes
        }

        /// "Chorus: 5 clean at 70 BPM, 0 misses, 8 min".
        public var line: String {
            let time = minutes > 0 ? ", \(minutes) min" : ""
            return
                "\(over.said): \(clean) clean\(StepTally.tempoText(cleanTempos)), \(StepTally.misses(missed))\(time)"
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
    /// A review's run through; nil for any other step, one not played,
    /// and in a report from before it was kept.
    public let runThrough: RunThrough?
    /// Reps over something besides the step's own stretch of the song, in
    /// the order first played; none in a step that isn't on the song.
    public let passages: [Passage]

    /// `clean` and `missed` reps, the clean ones at `cleanTempos`,
    /// `changes`, the `firstRun` or `runThrough`, and `passages` besides.
    public init(
        clean: Int, missed: Int, cleanTempos: ClosedRange<Int>? = nil, changes: [Changes] = [],
        firstRun: FirstRun? = nil, runThrough: RunThrough? = nil, passages: [Passage] = []
    ) {
        self.clean = clean
        self.missed = missed
        self.cleanTempos = cleanTempos
        self.changes = changes
        self.firstRun = firstRun
        self.runThrough = runThrough
        self.passages = passages
    }

    /// "cold run not clean; 4 clean at 80–88 BPM, 1 miss; G→C: 18 then 21
    /// in a minute"; nil when nothing was played or timed. A run not clean
    /// is a miss, the button's word, never "missed", which reads as skipped.
    public var line: String? {
        var parts: [String] = []
        if let runThrough { parts.append(runThrough.line) }
        if let firstRun {
            let run = firstRun.isDaysColdRun ? "cold run" : "first run"
            parts.append("\(run) \(firstRun.isClean ? "clean" : "not clean")")
        }
        if clean + missed > 0 {
            parts.append("\(clean) clean\(Self.tempoText(cleanTempos)), \(Self.misses(missed))")
        }
        parts += passages.map(\.line)
        if let onceMore = runThrough?.onceMoreLine { parts.append(onceMore) }
        parts += changeLines
        return parts.isEmpty ? nil : parts.joined(separator: "; ")
    }

    /// "1 miss", "3 misses", "0 misses".
    public static func misses(_ count: Int) -> String {
        count == 1 ? "1 miss" : "\(count) misses"
    }

    /// " at 80–88 BPM", " at 88 BPM", or nothing without a tempo.
    static func tempoText(_ cleanTempos: ClosedRange<Int>?) -> String {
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
    /// How many sessions' tallies a page reads in one turn of the main
    /// actor: about 3 ms a session on a decade's history.
    public static let sessionsTalliedAPart = 8

    /// What each step of `person`'s finished sessions with `ids`, on the
    /// days that begin in `interval` in `calendar` (``days(for:in:calendar:)``),
    /// came to, by session and then by the step's order, as
    /// ``tally(of:calendar:)`` says it. Read afresh by id, so a session no
    /// longer kept is left out, never read: a page reads a few sessions
    /// at a time, with its turn ended between.
    public func tallies(
        ofSessions ids: [UUID], of person: Person, in interval: DateInterval,
        calendar: Calendar = .current
    ) throws -> [UUID: [Int: StepTally]] {
        let days = DayNumber.rawValues(beginningIn: interval, in: calendar)
        let sessions = try Self.withReps(
            SessionsWanted(of: person, days: days).oldestFirst(withIDs: ids), in: context)
        let read = try tallyReads(
            for: sessions.flatMap(\.orderedSteps), of: person, calendar: calendar)
        var tallies: [UUID: [Int: StepTally]] = [:]
        for session in sessions {
            var steps: [Int: StepTally] = [:]
            for step in session.orderedSteps where steps[step.order] == nil {
                steps[step.order] = tally(of: step, with: read, calendar: calendar)
            }
            tallies[session.id] = steps
        }
        return tallies
    }

    /// What `step` came to: a song step's first run, its reps after the
    /// cold run over its own stretch of the song and those over anything
    /// else, and, for a chord changes step, the minutes of changes its
    /// person timed between entering it and last leaving it (or the
    /// session's end), less those timed while a later chord changes step
    /// was open. `calendar` says which day a session was on.
    public func tally(of step: SessionStep, calendar: Calendar = .current) throws -> StepTally {
        let read = try tallyReads(for: [step], of: step.session.person, calendar: calendar)
        return tally(of: step, with: read, calendar: calendar)
    }

    /// What `step` came to, as ``tally(of:calendar:)`` says, from `read`.
    private func tally(
        of step: SessionStep, with read: TallyReads, calendar: Calendar
    ) -> StepTally {
        let (reps, passages) = ownReps(of: step)
        let cleanTempos = StepTally.cleanTempos(of: reps)
        var changes: [StepTally.Changes] = []
        if let timed = step.changesTimed {
            let later = step.laterChordStepWindows
            changes = read.minutes(in: timed)
                .filter { minute in !later.contains { $0.contains(minute.at) } }
                .map { StepTally.Changes(change: $0.change, count: $0.count) }
        }
        return StepTally(
            clean: reps.filter(\.isClean).count, missed: reps.filter { !$0.isClean }.count,
            cleanTempos: cleanTempos, changes: changes,
            firstRun: Self.firstRun(of: step, with: read, calendar: calendar),
            runThrough: runThrough(of: step),
            passages: passages)
    }

    /// What the tallies of `steps`, `person`'s, read beyond the steps,
    /// read once for them all, not once a step: the minutes of changes
    /// over the chord steps' time, and the cold runs over the days of the
    /// song steps' first runs.
    private func tallyReads(
        for steps: [SessionStep], of person: Person, calendar: Calendar
    ) throws -> TallyReads {
        var read = TallyReads()
        let timed = steps.compactMap(\.changesTimed)
        if let start = timed.map(\.start).min(), let end = timed.map(\.end).max() {
            read.minutes = try changeHistory(for: person, in: DateInterval(start: start, end: end))
        }
        let firsts = steps.compactMap(\.firstRunWithoutAColdRun)
        if let earliest = firsts.min(), let latest = firsts.max() {
            read.coldRuns = try coldRuns(
                of: person, onDayOf: earliest, before: latest, calendar: calendar)
        }
        return read
    }

    /// The run a step whose coach asks for one alone leads with: the
    /// day's cold run, played in it, or else its first rep, a first run,
    /// when the day's cold run of the session's song came before it,
    /// earlier in the session or in an earlier sitting.
    private static func firstRun(
        of step: SessionStep, with read: TallyReads, calendar: Calendar
    ) -> StepTally.FirstRun? {
        guard step.asksForItsFirstRun, let first = step.orderedReps.first else { return nil }
        if let cold = step.orderedReps.first(where: \.isColdRun) {
            return StepTally.FirstRun(isDaysColdRun: true, isClean: cold.isClean)
        }
        guard let song = step.session.songID,
            read.coldRuns.contains(where: {
                $0.song == song
                    && $0.isOnDay(of: first.playedAt, before: first.playedAt, in: calendar)
            })
        else { return nil }
        return StepTally.FirstRun(isDaysColdRun: false, isClean: first.isClean)
    }
}

/// What some steps' tallies read beyond the steps themselves.
private struct TallyReads {
    /// The person's minutes of chord changes over the chord steps' time.
    var minutes: [ChangeMinute] = []
    /// The person's cold runs over the days of the song steps' first runs.
    var coldRuns: [SongColdRun] = []

    /// The minutes timed in `timed`, its end left out.
    func minutes(in timed: DateInterval) -> [ChangeMinute] {
        minutes.filter { $0.at >= timed.start && $0.at < timed.end }
    }
}

extension SessionStep {
    /// Whether minutes of chord changes are timed in it: only the chord
    /// changes step (`StepKind.chordChanges`) times them. Counting by time
    /// alone, a step returned to would also claim the minutes timed in the
    /// steps between its first entry and its last exit.
    fileprivate var timesChanges: Bool { kind == .chordChanges }

    /// When it timed chord changes: from entering it to last leaving it,
    /// or the session's end; nil for a step that times none, or never
    /// opened.
    fileprivate var changesTimed: DateInterval? {
        guard timesChanges, let start = startedAt, let end = endedAt ?? session.endedAt,
            end > start
        else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// When its first run was played, for a step that asks for one and
    /// played no cold run of its own: the day's cold run, played before
    /// it, would make it a first run.
    fileprivate var firstRunWithoutAColdRun: Date? {
        guard asksForItsFirstRun, !orderedReps.contains(where: \.isColdRun) else { return nil }
        return orderedReps.first?.playedAt
    }

    /// Whether its coach asks for a run alone before counting: the song's,
    /// as `StepKind.startsWithColdRun` says in Practice.
    fileprivate var asksForItsFirstRun: Bool { kind == .song }

    /// When the session's chord changes steps started after this one were
    /// open. A long session has one in each stretch; returned to, this
    /// step's time spans a later one's, and a minute timed in the later
    /// step is that step's alone.
    fileprivate var laterChordStepWindows: [DateInterval] {
        guard let start = startedAt else { return [] }
        return session.orderedSteps.compactMap { other in
            guard other.timesChanges, let otherStart = other.startedAt, otherStart > start,
                let otherEnd = other.endedAt ?? session.endedAt, otherEnd > otherStart
            else { return nil }
            return DateInterval(start: otherStart, end: otherEnd)
        }
    }
}
