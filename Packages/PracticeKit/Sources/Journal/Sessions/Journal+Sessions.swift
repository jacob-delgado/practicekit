import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Starts a session for `person` on `song` with its planned steps,
    /// each a step of the method and its minutes, on its session's song.
    public func startSession(
        for person: Person, song: SongID?, steps: [(step: MethodStep, minutes: Int)],
        at date: Date
    ) throws -> PracticeSession {
        try startSession(
            for: person, song: song,
            steps: steps.map { SessionStep.Plan(step: $0.step, minutes: $0.minutes) }, at: date)
    }

    /// Records that `step` is being practiced from `date` (its first start is
    /// kept when the person comes back to it).
    public func enter(_ step: SessionStep, at date: Date) throws {
        try write {
            if step.startedAt == nil { step.startedAt = date }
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
    /// only in one that plays none (``Failure/wrongKindOfTempo``).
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
        }
    }

    /// Whether `person` had played the cold run of `song` by `date`, on
    /// its day. The day's first play of a song is its cold
    /// run; a later sitting that day plays it warm from the earlier one, so
    /// its first run is an ordinary rep.
    ///
    /// Bounded by the person's sessions begun since the day before (a
    /// sitting may run past midnight), through their (person, startedAt)
    /// index; the song is checked on the day's few cold runs.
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
    /// midnight), each with its session's song.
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

    /// Ends `session` as finished at `date` with the seconds it spent
    /// paused, pacing no step.
    public func finish(_ session: PracticeSession, at date: Date, pausedSeconds: Double) throws {
        try end(session, as: .finished, at: date, pausedSeconds: pausedSeconds, stepSeconds: [])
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
        Self.heldTempoLines(
            of: try sessions(for: person, in: interval), inARow: inARow, calendar: calendar)
    }

    /// `sessions`' tempo held for `inARow` clean runs in a row, each day,
    /// as ``heldTempoLines(for:in:inARow:calendar:)`` reads them, finished
    /// or not: a session under way holds what it has played so far.
    public func heldTempoLines(
        of sessions: [PracticeSession], inARow: Int, calendar: Calendar = .current
    ) -> HeldTempoLines {
        Self.heldTempoLines(of: sessions, inARow: inARow, calendar: calendar)
    }

    /// The tempo each of `person`'s finished sessions in `interval` began
    /// from, by session: its song's, held for `inARow` clean runs in a row
    /// of the whole song, on the latest day held before the session
    /// started, as ``heldTempoLines(for:in:inARow:calendar:)`` reads
    /// the sessions before it. None for a session without a song, or whose
    /// song wasn't held before it. The history is read once, however many
    /// sessions.
    public func lastHeldTempos(
        for person: Person, in interval: DateInterval, inARow: Int,
        calendar: Calendar = .current
    ) throws -> [UUID: Int] {
        let history = try sessions(
            for: person, in: DateInterval(start: .distantPast, end: interval.end))
        var lines = HeldTempoLines.Builder()
        var lastHeld: [UUID: Int] = [:]
        // Sessions begun at the same moment hold nothing before each other.
        let byStart = Dictionary(grouping: history, by: \.startedAt)
        for start in byStart.keys.sorted() {
            let together = byStart[start] ?? []
            for session in together where start >= interval.start {
                lastHeld[session.id] = session.songID.flatMap { lines.latestHeld(ofSong: $0) }
            }
            for session in together {
                Self.hold(session, in: &lines, inARow: inARow, calendar: calendar)
            }
        }
        return lastHeld
    }

    private static func heldTempoLines(
        of sessions: [PracticeSession], inARow: Int, calendar: Calendar
    ) -> HeldTempoLines {
        var lines = HeldTempoLines.Builder()
        for session in sessions {
            hold(session, in: &lines, inARow: inARow, calendar: calendar)
        }
        return lines.lines
    }

    /// Adds to `lines` each tempo `session` held for `inARow` clean runs
    /// in a row.
    static func hold(
        _ session: PracticeSession, in lines: inout HeldTempoLines.Builder, inARow: Int,
        calendar: Calendar
    ) {
        guard let tempo = session.song?.tempo else { return }
        hold(
            SessionFacts(session, calendar: calendar), of: session, at: tempo, in: &lines,
            inARow: inARow)
    }

    /// Adds to `lines` each tempo `facts`, `session`'s, held for `inARow`
    /// clean runs in a row, and each clean run's, read at `tempo`: its
    /// sections named as its song names them now. The song's few sections
    /// name them, not the session's every rep: a long read holds
    /// thousands of sessions.
    static func hold(
        _ facts: SessionFacts, of session: PracticeSession, at tempo: SongTempo,
        in lines: inout HeldTempoLines.Builder, inARow: Int
    ) {
        guard let song = facts.song else { return }
        var names: [SectionID: String]?
        func coverage(_ section: SectionID?) -> RepCoverage {
            guard let section else { return .wholeSong }
            if names == nil { names = session.song?.sectionNames ?? [:] }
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
    public static func heldTempoEachDay(
        of reps: [RepRecord], inARow: Int, calendar: Calendar = .current
    ) -> [Date: Int] {
        Dictionary(heldTempos(of: reps, inARow: inARow, calendar: calendar), uniquingKeysWith: max)
    }

    /// The tempo each run of `inARow` clean warm reps of `reps`, reps of
    /// one step in the order played, held, by the day it ended
    /// (``HeldRuns``).
    static func heldTempos(
        of reps: [RepRecord], inARow: Int, calendar: Calendar
    ) -> [(Date, Int)] {
        let songTempo = reps.first?.songTempo
        return HeldRuns.held(
            of: reps.map { RepFacts($0, calendar: calendar) }, inARow: inARow,
            tempo: { $0.bpm(on: songTempo) }
        )
        .map { ($0.day, $0.tempo) }
    }

    /// The days in `interval` that count as practice for `person`, each at
    /// the start of its day, and whether it was full or short: a day with a
    /// finished session, however short, or playing counted as practice; and
    /// a lesson day, which is full.
    public func practiceDays(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [Date: JournalDay.Kind] {
        Self.practiceDays(
            in: try days(for: person, in: interval, calendar: calendar),
            lessonDays: try lessonDays(for: person, in: interval, calendar: calendar))
    }

    /// The practice days of `days`, with `lessonDays`, which are full.
    static func practiceDays(
        in days: [JournalDay], lessonDays: Set<Date>
    ) -> [Date: JournalDay.Kind] {
        var kinds = Dictionary(uniqueKeysWithValues: days.map { ($0.day, $0.kind) })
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
    /// step never entered or cut short.
    public var pacedSteps: [PacedStep] {
        orderedSteps.compactMap { step in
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

    /// Its sections' names now, by identity: its steps' parts, and the
    /// sections its reps covered.
    public var sectionNames: [SectionID: String] {
        var names: [SectionID: String] = [:]
        for step in steps ?? [] {
            if let part = step.itemSection { names[part.sectionID] = part.name }
            for rep in step.reps ?? [] {
                if let section = rep.coveredSection { names[section.sectionID] = section.name }
            }
        }
        return names
    }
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
