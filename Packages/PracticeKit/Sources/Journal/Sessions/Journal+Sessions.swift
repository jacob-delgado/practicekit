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

    /// `person`'s steps paced as their sessions ended: each with the
    /// seconds planned for it and the seconds it took.
    public func pacedSteps(of person: Person) throws -> [SessionStep] {
        let id = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<SessionStep>(
                predicate: #Predicate {
                    $0.session.person.persistentModelID == id && $0.actualSeconds != nil
                }))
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

    /// Records one rep in `step`, with the song's guitar part as it was
    /// heard, over what of the song it `covering`, and, over a section or
    /// a plain loop, the `loop` it was played over.
    public func recordRep(
        clean: Bool, coldRun: Bool, tempoBPM: Int?, guitar: GuitarPart = .heard,
        keyShiftSemitones: Int = 0, covering: RepCoverage = .wholeSong,
        over loop: RepLoop? = nil, in step: SessionStep, at date: Date
    ) throws {
        try write {
            let rep = RepRecord(
                isClean: clean, isColdRun: coldRun, tempoBPM: tempoBPM, playedAt: date)
            context.insert(rep)
            rep.step = step
            if guitar == .silent { markGuitarOff(rep, in: step) }
            markKeyShift(keyShiftSemitones, of: rep, in: step)
            markCoverage(covering, of: rep, in: step)
            markLoop(loop, of: rep, covering: covering, in: step)
        }
    }

    /// Whether `person` had played the cold run of `song` by `date`, on
    /// its day. The day's first play of a song is its cold
    /// run; a later sitting that day plays it warm from the earlier one, so
    /// its first run is an ordinary rep.
    public func hasPlayedColdRun(
        ofSong song: SongID, for person: Person, onDayOf date: Date,
        calendar: Calendar = .current
    ) throws -> Bool {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return false }
        let start = day.start
        let descriptor = FetchDescriptor<RepRecord>(
            predicate: #Predicate { $0.isColdRun && $0.playedAt >= start && $0.playedAt < date })
        let personID = person.id
        return try context.fetch(descriptor).contains {
            $0.step?.session.person.id == personID && $0.step?.session.songID == song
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
        let (start, end) = (interval.start, interval.end)
        let personID = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.startedAt >= start
                        && $0.startedAt < end && $0.endedAt != nil
                },
                sortBy: [SortDescriptor(\.startedAt)]))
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
        try Self.heldTempoLines(
            of: sessions(for: person, in: interval), coverages: coverages(of: person),
            inARow: inARow, calendar: calendar)
    }

    /// `sessions`' tempo held for `inARow` clean runs in a row, each day,
    /// as ``heldTempoLines(for:in:inARow:calendar:)`` reads them, finished
    /// or not: a session under way holds what it has played so far.
    public func heldTempoLines(
        of sessions: [PracticeSession], inARow: Int, calendar: Calendar = .current
    ) throws -> HeldTempoLines {
        try Self.heldTempoLines(
            of: sessions, coverages: coverages(in: sessions), inARow: inARow, calendar: calendar)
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
        let coverages = try coverages(of: person)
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
                Self.hold(
                    session, in: &lines, coverages: coverages, inARow: inARow, calendar: calendar)
            }
        }
        return lastHeld
    }

    private static func heldTempoLines(
        of sessions: [PracticeSession], coverages: Coverages, inARow: Int, calendar: Calendar
    ) -> HeldTempoLines {
        var lines = HeldTempoLines.Builder()
        for session in sessions {
            hold(session, in: &lines, coverages: coverages, inARow: inARow, calendar: calendar)
        }
        return lines.lines
    }

    /// Adds to `lines` each tempo `session` held for `inARow` clean runs
    /// in a row.
    private static func hold(
        _ session: PracticeSession, in lines: inout HeldTempoLines.Builder,
        coverages: Coverages, inARow: Int, calendar: Calendar
    ) {
        guard let song = session.songID else { return }
        for step in session.orderedSteps where step.playsTheSessionsSong {
            for stretch in coverages.stretches(of: step) where stretch.coverage != .loop {
                for (day, bpm) in heldTempos(of: stretch.reps, inARow: inARow, calendar: calendar) {
                    lines.hold(bpm, on: day, over: stretch.coverage, of: song)
                }
                for rep in stretch.reps where rep.isClean && !rep.isColdRun {
                    guard let bpm = rep.tempoBPM else { continue }
                    lines.play(
                        bpm, on: calendar.startOfDay(for: rep.playedAt), over: stretch.coverage,
                        of: song)
                }
            }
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

    /// The tempo each run of `inARow` clean warm reps of `reps`, in the
    /// order played, held, by the day it ended.
    static func heldTempos(
        of reps: [RepRecord], inARow: Int, calendar: Calendar
    ) -> [(Date, Int)] {
        guard inARow > 0 else { return [] }
        var run: [RepRecord] = []
        var held: [(Date, Int)] = []
        for rep in reps where !rep.isColdRun {
            guard rep.isClean, rep.tempoBPM != nil else {
                run = []
                continue
            }
            run = Array((run + [rep]).suffix(inARow))
            if run.count == inARow, let slowest = run.compactMap(\.tempoBPM).min() {
                held.append((calendar.startOfDay(for: rep.playedAt), slowest))
            }
        }
        return held
    }

    /// The days in `interval` that count as practice for `person`, each at
    /// the start of its day, and whether it was full or short: a day with a
    /// finished session, however short, or playing counted as practice; and
    /// a lesson day, which is full.
    public func practiceDays(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [Date: JournalDay.Kind] {
        var kinds = Dictionary(
            uniqueKeysWithValues: try days(for: person, in: interval, calendar: calendar)
                .map { ($0.day, $0.kind) })
        for lesson in try lessonDays(for: person, in: interval) {
            kinds[calendar.startOfDay(for: lesson)] = .full
        }
        return kinds
    }
}

extension Journal {
    /// The goals of `person` on the day containing `date`, in the order
    /// added: those for that day, and each teacher's goal that runs
    /// through it.
    public func goals(
        for person: Person, on date: Date, calendar: Calendar = .current
    ) throws -> [Goal] {
        let day = calendar.startOfDay(for: date)
        let personID = person.id
        let running = Set(
            try context.fetch(
                FetchDescriptor<GoalDueDay>(
                    predicate: #Predicate { $0.personID == personID && $0.day >= day })
            ).map(\.goalID))
        let descriptor = FetchDescriptor<Goal>(
            predicate: #Predicate { $0.day <= day }, sortBy: [SortDescriptor(\.createdAt)])
        return try context.fetch(descriptor).filter { goal in
            goal.person?.id == personID && (goal.day == day || running.contains(goal.id))
        }
    }

    /// Adds a goal for `person` on the day containing `date`: a number to
    /// reach (`target`) on an item (`item`, its key) when it has them. A
    /// goal `due` on a later day runs every day until that one, as a
    /// teacher's does.
    @discardableResult
    public func addGoal(
        _ text: String, kind: Goal.Kind, target: Int? = nil, item: String? = nil,
        source: Goal.Source, for person: Person, on date: Date, by due: Date? = nil,
        calendar: Calendar = .current
    ) throws -> Goal {
        try write {
            try insertGoal(
                text, kind: kind, target: target, item: item, source: source, for: person, on: date,
                by: due, calendar: calendar)
        }
    }

    /// ``addGoal(_:kind:target:item:source:for:on:by:calendar:)``'s change,
    /// within a write.
    @discardableResult
    func insertGoal(
        _ text: String, kind: Goal.Kind, target: Int? = nil, item: String? = nil,
        source: Goal.Source, for person: Person, on date: Date, by due: Date? = nil,
        calendar: Calendar = .current
    ) throws -> Goal {
        let day = calendar.startOfDay(for: date)
        let goal = Goal(person: person, day: day, kind: kind, text: text, source: source)
        context.insert(goal)
        if let target {
            context.insert(GoalTarget(goalID: goal.id, personID: person.id, value: target))
        }
        if let item {
            context.insert(GoalItem(goalID: goal.id, personID: person.id, key: item))
        }
        if let due = due.map(calendar.startOfDay(for:)), due > day {
            context.insert(GoalDueDay(goalID: goal.id, personID: person.id, day: due))
        }
        return goal
    }

    /// The days each of `goals` is on Today, by goal identity.
    public func days(of goals: [Goal]) throws -> [UUID: GoalDays] {
        let ids = Set(goals.map(\.id))
        let due = try context.fetch(FetchDescriptor<GoalDueDay>())
            .filter { ids.contains($0.goalID) }
            .reduce(into: [UUID: Date]()) { $0[$1.goalID] = $1.day }
        return goals.reduce(into: [:]) { days, goal in
            days[goal.id] = due[goal.id].map { .until(from: goal.day, by: $0) } ?? .day(goal.day)
        }
    }

    /// The targets of `goals` that have one, by goal identity.
    public func targets(of goals: [Goal]) throws -> [UUID: Int] {
        let ids = Set(goals.map(\.id))
        return try context.fetch(FetchDescriptor<GoalTarget>())
            .filter { ids.contains($0.goalID) }
            .reduce(into: [:]) { $0[$1.goalID] = $1.value }
    }

    /// The items of `goals` that name one, as keys, by goal identity.
    public func items(of goals: [Goal]) throws -> [UUID: String] {
        let ids = Set(goals.map(\.id))
        return try context.fetch(FetchDescriptor<GoalItem>())
            .filter { ids.contains($0.goalID) }
            .reduce(into: [:]) { $0[$1.goalID] = $1.key }
    }

    /// Marks `goal` met or not.
    public func setDone(_ goal: Goal, _ isDone: Bool) throws {
        try write {
            goal.isDone = isDone
        }
    }

    /// Removes `goal`, and its target, item and due day.
    public func remove(_ goal: Goal) throws {
        try write {
            let id = goal.id
            try context.delete(model: GoalTarget.self, where: #Predicate { $0.goalID == id })
            try context.delete(model: GoalItem.self, where: #Predicate { $0.goalID == id })
            try context.delete(model: GoalDueDay.self, where: #Predicate { $0.goalID == id })
            context.delete(goal)
        }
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
