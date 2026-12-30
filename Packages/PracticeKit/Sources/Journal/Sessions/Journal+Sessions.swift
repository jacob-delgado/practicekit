import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Starts a session for `person` on `song` with its planned steps,
    /// each a step of the method and its minutes, on its session's song,
    /// on the day of `date` in `calendar`'s time zone.
    public func startSession(
        for person: Person, song: SongID?, steps: [(step: MethodStep, minutes: Int)],
        at date: Date, calendar: Calendar = .current
    ) throws -> PracticeSession {
        try startSession(
            for: person, song: song,
            steps: steps.map { SessionStep.Plan(step: $0.step, minutes: $0.minutes) }, at: date,
            calendar: calendar)
    }

    /// Records that `step` is being practiced from `date` (its first start is
    /// kept when the person comes back to it, and its last leaving
    /// forgotten until it is left again, as it is on once more).
    public func enter(_ step: SessionStep, at date: Date) throws {
        try write {
            if step.startedAt == nil { step.startedAt = date }
            step.endedAt = nil
        }
    }

    /// Records that `step` was left at `date`.
    public func leave(_ step: SessionStep, at date: Date) throws {
        try write {
            step.endedAt = date
        }
    }

    /// Records one rep in `step` at `tempo`, with the song's guitar part
    /// as it was heard, over what of the song it `covering`, and, over a
    /// section or a plain loop, the `loop` it was played over. A song's
    /// speed only in a step that plays a song, and a metronome's tempo
    /// only in one that plays none (``Failure/wrongKindOfTempo``). A rep
    /// kept after its session ended, as Try Again keeps one, folds its
    /// day's summaries afresh.
    public func recordRep(
        clean: Bool, coldRun: Bool, tempo: RepTempo, guitar: GuitarPart = .heard,
        keyShiftSemitones: Int = 0, covering: RepCoverage = .wholeSong,
        over loop: RepLoop? = nil, in step: SessionStep, at date: Date
    ) throws {
        try write {
            guard step.step.keeps(tempo) else { throw Failure.wrongKindOfTempo }
            let rep = RepRecord(
                step: step, isClean: clean, isColdRun: coldRun, tempo: tempo, playedAt: date)
            context.insert(rep)
            rep.isGuitarOff = guitar == .silent
            rep.keyShiftSemitones = keyShiftSemitones
            try mark(rep, covering: covering, over: loop)
            try rederiveIfEnded(step.session)
        }
    }

    /// Whether `person` had played the cold run of `song` by `date`, on
    /// its day. The day's first play of a song is its cold
    /// run; a later sitting that day plays it warm from the earlier one, so
    /// its first run is an ordinary rep.
    ///
    /// Bounded by the person's sessions begun from the day before (a
    /// sitting may run past midnight) until `date`, through their
    /// (person, startedAt) index, so a moment with years of history after
    /// it reads two days; the song is checked on the day's few cold runs.
    public func hasPlayedColdRun(
        ofSong song: SongID, for person: Person, onDayOf date: Date,
        calendar: Calendar = .current
    ) throws -> Bool {
        try coldRuns(of: person, onDayOf: date, before: date, calendar: calendar).contains {
            $0.song == song
        }
    }

    /// `person`'s cold runs from the start of `date`'s day until `end`, in
    /// sessions begun that day or the day before (a sitting past
    /// midnight), and before `end`, as a run is played once its session
    /// has begun; each with its session's song.
    func coldRuns(
        of person: Person, onDayOf date: Date, before end: Date, calendar: Calendar
    ) throws -> [SongColdRun] {
        guard let day = calendar.dateInterval(of: .day, for: date),
            let dayBefore = calendar.date(byAdding: .day, value: -1, to: day.start)
        else { return [] }
        let start = day.start
        let personID = person.persistentModelID
        var descriptor = FetchDescriptor<RepRecord>(
            predicate: #Predicate {
                $0.isColdRun && $0.playedAt >= start && $0.playedAt < end
                    && $0.step.session.person.persistentModelID == personID
                    && $0.step.session.startedAt >= dayBefore
                    && $0.step.session.startedAt < end
            })
        descriptor.relationshipKeyPathsForPrefetching = [\.step]
        return try context.fetch(descriptor).map {
            SongColdRun(
                song: $0.step.session.songID, playedAt: $0.playedAt,
                sessionBegan: $0.step.session.startedAt)
        }
    }

    /// Saves the seconds `session` has spent paused so far, after each
    /// pause, so a session the app never got to end (a quit or a crash)
    /// doesn't count its pauses as practice.
    public func savePaused(_ session: PracticeSession, seconds: Double) throws {
        try write {
            session.pausedSeconds = seconds
        }
    }

    /// Saves the seconds `session` has spent tuning so far, pauses left
    /// out, at each move to another step, so a session the app never got
    /// to end (a quit or a crash) leaves out the tuning its run measured.
    public func saveTuning(_ session: PracticeSession, seconds: Double) throws {
        try write {
            session.tuningSeconds = seconds
        }
    }

    /// Ends `session` as finished at `date` with the seconds it spent
    /// paused, pacing no step; with no run to measure its tuning, the
    /// tuning kept as it ran (``saveTuning(_:seconds:)``).
    public func finish(_ session: PracticeSession, at date: Date, pausedSeconds: Double) throws {
        try end(
            session, as: .finished, at: date,
            measured: .init(
                pausedSeconds: pausedSeconds, tuningSeconds: session.tuningSeconds,
                stepSeconds: []))
    }

    /// Records how `session` felt and the person's note.
    public func rate(
        _ session: PracticeSession, feeling: PracticeSession.Feeling?, note: String
    ) throws {
        try write {
            session.feeling = feeling
            session.note = note
        }
    }

    /// The finished sessions of `person` that started in `interval`, oldest
    /// first.
    public func sessions(for person: Person, in interval: DateInterval) throws -> [PracticeSession]
    {
        try context.fetch(SessionsWanted(of: person, in: interval).oldestFirst())
    }

    /// The finished sessions of `person` that count for the days that
    /// begin within `interval` where `calendar` names them, each the day
    /// it began where it began, oldest first.
    public func sessions(
        for person: Person, onDaysIn interval: DateInterval, calendar: Calendar
    ) throws -> [PracticeSession] {
        try context.fetch(
            SessionsWanted(
                of: person, days: DayNumber.rawValues(beginningIn: interval, in: calendar)
            ).oldestFirst())
    }

    /// Hands `read` `person`'s finished sessions that count for the days
    /// that begin within `interval` where `calendar` names them, oldest
    /// first, their steps and reps read with them, in a context of its own
    /// that never saves: good only during the call, so `read` keeps
    /// values. Weeks of daily practice are thousands of reps, which read
    /// in the writing context took a fetch for each step's and stayed
    /// registered there, slowing each save after.
    public func withSessions<Value>(
        for person: Person, onDaysIn interval: DateInterval, calendar: Calendar,
        _ read: ([PracticeSession]) throws -> Value
    ) throws -> Value {
        let reading = readingContext()
        let days = DayNumber.rawValues(beginningIn: interval, in: calendar)
        let sessions = try Self.withReps(
            SessionsWanted(of: person, days: days).oldestFirst(), in: reading)
        return try withExtendedLifetime(reading) { try read(sessions) }
    }

    /// `person`'s finished sessions on `song` begun in `interval`, oldest
    /// first: one song's history, read through its own sessions, never
    /// the person's whole.
    public func sessions(
        for person: Person, onSong song: SongID, in interval: DateInterval
    ) throws -> [PracticeSession] {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return [] }
        return try context.fetch(
            SessionsWanted(of: person, onSong: recordID, in: interval).oldestFirst())
    }

    /// Each song's tempo held for `inARow` clean runs in a row, each day
    /// in `interval`, oldest first: the method's measure, where one lucky
    /// run would overstate it. A run of five is held at its slowest rep's
    /// tempo. The whole song's runs make its line and each section's make
    /// that section's; a plain loop's make none. In a row means back to
    /// back: a run over anything else, a loop included, starts the count
    /// again, as fixing a passage in between would overstate how surely
    /// it is played. Only the steps that play the session's song count,
    /// each on its own, cold runs aside. A miss, or a rep without a tempo,
    /// starts the count again. A day without such a run has no point:
    /// blank, never zero.
    public func heldTempoLines(
        for person: Person, in interval: DateInterval, inARow: Int,
        calendar: Calendar = .current
    ) throws -> HeldTempoLines {
        let days = DayNumber.rawValues(beginningIn: interval, in: calendar)
        return Self.heldTempoLines(
            of: try context.fetch(SessionsWanted(of: person, days: days).oldestFirst()),
            inARow: inARow, calendar: calendar)
    }

    /// `sessions`' tempo held for `inARow` clean runs in a row, each day,
    /// as ``heldTempoLines(for:in:inARow:calendar:)`` reads them, finished
    /// or not: a session under way holds what it has played so far.
    public func heldTempoLines(
        of sessions: [PracticeSession], inARow: Int, calendar: Calendar = .current
    ) -> HeldTempoLines {
        Self.heldTempoLines(of: sessions, inARow: inARow, calendar: calendar)
    }

    /// The tempos `step` alone held for `inARow` clean runs in a row, as
    /// ``heldTempoLines(of:inARow:calendar:)-([PracticeSession],_,_)``
    /// reads its session's: what its own runs held, which its pass steps
    /// from, never another step's.
    public func heldTempoLines(
        of step: SessionStep, inARow: Int, calendar: Calendar = .current
    ) -> HeldTempoLines {
        var lines = HeldTempoLines.Builder()
        let session = step.session
        if let tempo = session.song?.tempo {
            Self.hold(
                SessionFacts(of: step), at: tempo,
                sectionNames: { session.song?.sectionNames ?? [:] }, in: &lines, inARow: inARow)
        }
        return lines.lines(in: calendar)
    }

    /// The tempo each of `person`'s finished sessions on the days that
    /// begin within `interval` where `calendar` names them began from, by
    /// session: its song's, held for the method's clean runs in a row
    /// (`PracticeMethod.cleanInARow`) of the whole song, as
    /// ``heldTempoLines(for:in:inARow:calendar:)`` holds it, on the latest
    /// day held before, by the day each session counts for: the fastest
    /// of the sessions begun earlier on its own day, else the latest
    /// earlier day's. Sessions begun at the same moment hold nothing
    /// before each other. None for a session without a song, or whose
    /// song wasn't held before it. Only those days' sessions are read;
    /// what each song held before them, its day summaries say, a row a
    /// song.
    /// Throws ``Failure/derivedFactsUpdating`` while they are rebuilt.
    public func lastHeldTempos(
        for person: Person, onDaysIn interval: DateInterval, calendar: Calendar
    ) throws -> [UUID: Int] {
        try checkDerivedFactsCurrent(of: person)
        let days = DayNumber.rawValues(beginningIn: interval, in: calendar)
        let sessions = try context.fetch(SessionsWanted(of: person, days: days).oldestFirst())
        var lines = try heldBefore(days.lowerBound, onSongsOf: sessions, by: person)
        var lastHeld: [UUID: Int] = [:]
        let byStart = Dictionary(grouping: sessions) { Begun(day: $0.day, at: $0.startedAt) }
        for start in byStart.keys.sorted() {
            let together = byStart[start] ?? []
            for session in together {
                lastHeld[session.id] = session.songID.flatMap { lines.latestHeld(ofSong: $0) }
            }
            for session in together {
                Self.hold(session, in: &lines, inARow: PracticeMethod.cleanInARow)
            }
        }
        return lastHeld
    }

    /// The whole of each song of `sessions` as `person` held it on their
    /// latest day held before the day `day`, a ``DayNumber`` raw value,
    /// as its day summary keeps it, read at the song's tempo: a row a
    /// song, through the (person, song, day) index.
    private func heldBefore(
        _ day: Int, onSongsOf sessions: [PracticeSession], by person: Person
    ) throws -> HeldTempoLines.Builder {
        var lines = HeldTempoLines.Builder()
        let personID = person.persistentModelID
        let records = Dictionary(
            sessions.compactMap { $0.song.map { ($0.songID, $0) } },
            uniquingKeysWith: { first, _ in first })
        for (song, record) in records {
            let recordID = record.persistentModelID
            var newest = FetchDescriptor<SongDaySummary>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID
                        && $0.song.persistentModelID == recordID && $0.dayValue < day
                        && $0.heldSpeed != nil
                },
                sortBy: [SortDescriptor(\.dayValue, order: .reverse)])
            newest.fetchLimit = 1
            guard let row = try context.fetch(newest).first, let speed = row.heldSpeed,
                let bpm = record.tempo.bpm(atSpeed: speed)
            else { continue }
            lines.hold(bpm, on: row.day, over: .wholeSong, of: song)
        }
        return lines
    }

    /// When a session began: the day it counts for, then the moment.
    private struct Begun: Hashable, Comparable {
        let day: DayNumber
        let at: Date

        static func < (first: Begun, second: Begun) -> Bool {
            (first.day, first.at) < (second.day, second.at)
        }
    }

    private static func heldTempoLines(
        of sessions: [PracticeSession], inARow: Int, calendar: Calendar
    ) -> HeldTempoLines {
        var lines = HeldTempoLines.Builder()
        for session in sessions {
            hold(session, in: &lines, inARow: inARow)
        }
        return lines.lines(in: calendar)
    }

    /// Adds to `lines` each tempo `session` held for `inARow` clean runs
    /// in a row, on its day.
    static func hold(
        _ session: PracticeSession, in lines: inout HeldTempoLines.Builder, inARow: Int
    ) {
        guard let tempo = session.song?.tempo else { return }
        hold(
            SessionFacts(session), at: tempo,
            sectionNames: { session.song?.sectionNames ?? [:] }, in: &lines, inARow: inARow)
    }

    /// Adds to `lines` each tempo `facts` held for `inARow` clean runs in
    /// a row, and each clean run's, read at `tempo`, on the session's
    /// day: its sections named as its song names them now, by
    /// `sectionNames`, asked only once a section is met. The song's few
    /// sections name them, not the session's every rep: a long read holds
    /// thousands of sessions.
    static func hold(
        _ facts: SessionFacts, at tempo: SongTempo, sectionNames: () -> [SectionID: String],
        in lines: inout HeldTempoLines.Builder, inARow: Int
    ) {
        guard let song = facts.song else { return }
        var names: [SectionID: String]?
        func coverage(_ section: SectionID?) -> RepCoverage {
            guard let section else { return .wholeSong }
            if names == nil { names = sectionNames() }
            return .section(id: section, name: names?[section] ?? "")
        }
        for held in facts.heldSpeeds(inARow: inARow) {
            guard let bpm = tempo.bpm(atSpeed: held.speed) else { continue }
            lines.hold(bpm, on: held.day, over: coverage(held.section), of: song)
        }
        for played in facts.cleanSpeeds {
            guard let bpm = tempo.bpm(atSpeed: played.speed) else { continue }
            lines.play(bpm, on: played.day, over: coverage(played.section), of: song)
        }
    }

    /// Each day's fastest tempo held for `inARow` clean runs in a row of
    /// `reps`, played back to back, each run at its slowest rep, cold runs
    /// aside: the method's measure, which one lucky run would overstate.
    /// Each rep is on its session's day, past midnight too.
    public static func heldTempoEachDay(
        of reps: [RepRecord], inARow: Int
    ) -> [DayNumber: Int] {
        Dictionary(grouping: reps) { $0.step.session.day }.compactMapValues {
            heldTempos(of: $0, inARow: inARow).max()
        }
    }

    /// The tempo each run of `inARow` clean warm reps of `reps`, reps of
    /// one step in the order played, held (``HeldRuns``).
    static func heldTempos(of reps: [RepRecord], inARow: Int) -> [Int] {
        let songTempo = reps.first?.songTempo
        return HeldRuns.held(
            of: reps.map(RepFacts.init), inARow: inARow, tempo: { $0.bpm(on: songTempo) })
    }

    /// The days that begin in `interval` in `calendar` and count as
    /// practice for `person`, and whether each was full or short: a day
    /// with a finished session that has practice in it, however little,
    /// but not one that only tuned, or playing counted as practice, each
    /// on the day it counts for; and a lesson day, which is full.
    public func practiceDays(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [DayNumber: JournalDay.Kind] {
        Self.practiceDays(
            in: try days(for: person, in: interval, calendar: calendar),
            lessonDays: Set(try lessons(for: person, in: interval, calendar: calendar).map(\.day)))
    }

    /// The practice days of `days`, with `lessonDays`, which are full.
    static func practiceDays(
        in days: [JournalDay], lessonDays: Set<DayNumber>
    ) -> [DayNumber: JournalDay.Kind] {
        var kinds = Dictionary(uniqueKeysWithValues: days.map { ($0.number, $0.kind) })
        for lesson in lessonDays { kinds[lesson] = .full }
        return kinds
    }
}

/// A day's best clean tempo.
public struct DayTempo: Equatable, Sendable {
    /// The start of the day.
    public let day: Date
    /// Beats per minute.
    public let bpm: Int

    /// `bpm` on `day`.
    public init(day: Date, bpm: Int) {
        self.day = day
        self.bpm = bpm
    }
}

/// A step paced as its session ended: what it was, and the seconds
/// planned for it and taken.
public struct PacedStep: Equatable, Sendable {
    /// What the step was.
    public let kind: StepKind
    /// The seconds planned for it.
    public let plannedSeconds: Double
    /// The seconds it took.
    public let actualSeconds: Double

    /// A `kind` step planned for `plannedSeconds` that took `actualSeconds`.
    public init(kind: StepKind, plannedSeconds: Double, actualSeconds: Double) {
        self.kind = kind
        self.plannedSeconds = plannedSeconds
        self.actualSeconds = actualSeconds
    }
}

extension PracticeSession {
    /// Its steps paced as it ended, in order: none while it runs, nor a
    /// step never entered or cut short, nor Tune, which isn't timed
    /// (``PracticeVocabulary/StepKind/isTimed``), so is never over.
    public var pacedSteps: [PacedStep] {
        orderedSteps.filter(\.kind.isTimed).compactMap { step in
            step.actualSeconds.map {
                PacedStep(kind: step.kind, plannedSeconds: step.plannedSeconds, actualSeconds: $0)
            }
        }
    }
}

extension PracticeSession {
    /// The tempo of the song worked on, as it stands now, which its reps'
    /// speeds read against.
    public var songTempo: SongTempo? { song?.tempo }
}

/// A cold run, with its session's song and start.
struct SongColdRun {
    let song: SongID?
    let playedAt: Date
    let sessionBegan: Date

    /// Whether it was played on `date`'s day, before `end`, in a session
    /// begun that day or the day before, as
    /// ``Journal/hasPlayedColdRun(ofSong:for:onDayOf:calendar:)`` asks.
    func isOnDay(of date: Date, before end: Date, in calendar: Calendar) -> Bool {
        guard let day = calendar.dateInterval(of: .day, for: date),
            let dayBefore = calendar.date(byAdding: .day, value: -1, to: day.start)
        else { return false }
        return playedAt >= day.start && playedAt < end && sessionBegan >= dayBefore
    }
}
