import Foundation
import Journal
import PracticeVocabulary

/// SplitMix64: a seed replays the same numbers on every Mac and every
/// run, where the system's generator never does.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// Two people's practice of two songs, and their Daily Quizzes, over
/// three days, written at random through the journal's own writes: every
/// one that changes what a day's summaries, a song's reviews or a quiz
/// day's standings fold from (§2.4 of the derived-data design), and some
/// that change nothing they read. Each write is one the app could make,
/// so the journal refuses none: a person's sessions each keep to a slot
/// of their own, as one session runs at a time, a rep kept after its
/// session ended was played before that end, and an answer is kept at its
/// quiz's next place, after it ended too, as Try Again keeps one. Now and
/// then the store refuses the save of a write that inserts rows
/// (``writesRefused``): the write is made again, as Try Again makes it,
/// or left, as a person may leave it. Each session begins in UTC, in
/// Kiritimati, fourteen hours ahead, or in Pago Pago, eleven behind, so a
/// person's next session often counts for the day before: the date line
/// crossed eastward.
@MainActor
struct RandomHistory {
    /// How many writes a history makes.
    static let writes = 60
    /// How many writes are made at each turn of a rebuild.
    static let writesBetweenSlices = 3
    /// The calendar the readers read in, and some sessions begin in.
    static let calendar = DaySummaryFixture.calendar
    /// The calendars the sessions begin in.
    private static let calendars: [Calendar] =
        [calendar]
        + ["Pacific/Kiritimati", "Pacific/Pago_Pago"].map {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: $0) ?? .gmt
            return calendar
        }
    /// A person's slots for a session each day, three hours each from
    /// eight in the morning, UTC.
    private static let slotsADay = 5
    private static let slotSeconds: TimeInterval = 3 * 3_600
    /// How far into its slot a session may begin.
    private static let latestStart: TimeInterval = 30 * 60
    /// How far into its session a rep may be played, so the session ends
    /// within its slot.
    private static let latestRep: TimeInterval = slotSeconds - latestStart - 3_600
    /// The first day's start.
    static var firstDay: Date { DaySummaryFixture.day.start(in: calendar) }
    /// The days read: the three written, and one either side.
    static var daysRead: DateInterval {
        DateInterval(start: firstDay - 86_400, duration: 5 * 86_400)
    }

    private static let songA = SongID()
    private static let songB = SongID()
    private static let riff = RepLoop(seconds: 62...68, leeway: 2)
    private static let otherLoop = RepLoop(seconds: 140...150, leeway: 2)
    private static let speeds: [Double?] = [
        nil, 0, -0.1, 0.5, 0.6, 0.65, 0.7, 0.8, 0.85, 0.9, 1, 1.05,
    ]

    let journal: Journal
    let people: [Person]
    private let store: RefusingStore
    private var generator: SeededGenerator
    private var sessions: [PracticeSession] = []
    /// Each session's last rep, in seconds from its start.
    private var lastPlayed: [UUID: TimeInterval] = [:]
    /// Each person's slots taken, by person.
    private var slotsTaken: [UUID: Set<Int>] = [:]
    /// Each song's sections that can be chosen as a step's part.
    private var sections: [SongID: [SongSection]] = [:]
    private var songBInTrash = false
    private var quizzes: [QuizDay] = []
    /// Each quiz's answers kept, by its id.
    private var answersKept: [UUID: Int] = [:]

    init(seed: UInt64) throws {
        generator = SeededGenerator(seed: seed)
        let store = RefusingStore()
        self.store = store
        journal = try Journal.inMemory(knowing: Self.songA, Self.songB) { try store.save() }
        people = [
            try journal.addPerson(named: "Sam", role: .student),
            try journal.addPerson(named: "Alex", role: .student),
        ]
        for (song, parts) in [
            (Self.songA, [("Verse", 10.0, 30.0), ("Chorus", 30.0, 50.0)]),
            (Self.songB, [("Bridge", 20.0, 40.0)]),
        ] {
            for (name, start, end) in parts {
                let section = SongSection(name: name, start: start, end: end)
                try journal.section(section, of: song)
                sections[song, default: []].append(section)
            }
        }
        for person in people {
            for song in [Self.songA, Self.songB] {
                try journal.setStatus(.ableToPlay, of: song, for: person, at: Self.firstDay)
            }
        }
    }

    /// One write of a history's, made on it.
    private typealias Write = @MainActor (inout Self) async throws -> Void

    /// The writes a history makes, each with its share of the rolls.
    private static let writesByShare: [(rolls: Int, write: Write)] = [
        (12, { try $0.start() }),
        (39, { try $0.recordRep() }),
        (10, { try $0.keepRunThrough() }),
        (2, { try $0.keepOnceMore() }),
        (5, { try $0.changeStep() }),
        (12, { try $0.end() }),
        (3, { try $0.endUnfinished() }),
        (4, { try await $0.saveRiff() }),
        (4, { try $0.setStatus() }),
        (4, { try $0.changeSections() }),
        (5, { try $0.trashOrPutBack() }),
        (6, { try $0.startQuiz() }),
        (14, { try $0.answer() }),
        (4, { try $0.endQuiz() }),
        (2, { try $0.endUnfinishedQuizzes() }),
        (10, { try await $0.refuseAWrite() }),
    ]
    private static let rolls = writesByShare.map(\.rolls).reduce(0, +)

    /// Makes `count` writes at random.
    mutating func write(_ count: Int) async throws {
        for _ in 0..<count {
            var roll = Int.random(in: 0..<Self.rolls, using: &generator)
            for (rolls, write) in Self.writesByShare {
                guard roll < rolls else {
                    roll -= rolls
                    continue
                }
                try await write(&self)
                break
            }
        }
    }

    // MARK: The writes

    /// Starts a session in a slot its person hasn't taken, if one is
    /// left.
    private mutating func start() throws {
        let person = pick(people)
        let taken = slotsTaken[person.id, default: []]
        let free = (0..<(3 * Self.slotsADay)).filter { !taken.contains($0) }
        guard !free.isEmpty else { return }
        let slot = pick(free)
        slotsTaken[person.id, default: []].insert(slot)
        let song = chance(0.1) ? nil : pick(readySongs)
        let plans = (0..<Int.random(in: 1...3, using: &generator)).map { _ in plan(on: song) }
        var start =
            Self.firstDay + Double(slot / Self.slotsADay) * 86_400 + 8 * 3_600
            + Double(slot % Self.slotsADay) * Self.slotSeconds
            + Double(Int.random(in: 0..<Int(Self.latestStart), using: &generator))
        while sessions.contains(where: { $0.startedAt == start }) { start += 1 }
        let session = try journal.startSession(
            for: person, song: song, steps: plans, at: start, calendar: pick(Self.calendars))
        sessions.append(session)
    }

    /// A step on `song`, the session's: the song (a part of it, or the
    /// cold run), eyes closed, a review of a song, or tuning.
    private mutating func plan(on song: SongID?) -> SessionStep.Plan {
        switch Int.random(in: 0..<6, using: &generator) {
        case 0: return .init(step: .coldRun, minutes: 2)
        case 1:
            let part = song.flatMap { chance(0.5) ? pickPart(of: $0) : nil }
            return .init(step: .song, minutes: 10, item: part.map { .section(id: $0.id) })
        case 2: return .init(step: .eyesClosed, minutes: 3)
        case 3, 4: return .init(step: .review, minutes: 5, item: .song(pick(readySongs)))
        default: return .init(step: .tune, minutes: 2)
        }
    }

    /// A rep after the session's last, within it: before its end, once
    /// it ended.
    private mutating func recordRep() throws {
        guard !sessions.isEmpty else { return }
        let session = pick(sessions)
        let step = pick(session.orderedSteps)
        let played =
            (lastPlayed[session.id] ?? 0) + Double(Int.random(in: 1...300, using: &generator))
        let latest =
            session.endedAt.map { $0.timeIntervalSince(session.startedAt) } ?? Self.latestRep
        guard played <= latest else { return }
        lastPlayed[session.id] = played
        guard step.kind.playsSong else {
            let tempo: RepTempo =
                chance(0.5)
                ? .metronome(bpm: Int.random(in: 60...120, using: &generator)) : .unmeasured
            try journal.recordRep(
                clean: chance(0.7), coldRun: false, tempo: tempo, in: step,
                at: session.startedAt + played)
            return
        }
        let (covering, loop) = coverage()
        try journal.recordRep(
            clean: chance(0.7), coldRun: chance(0.15),
            tempo: pick(Self.speeds).map { .song(speed: $0) } ?? .unmeasured,
            guitar: chance(0.2) ? .silent : .heard,
            keyShiftSemitones: chance(0.2) ? pick([-1, 2]) : 0, covering: covering, over: loop,
            in: step, at: session.startedAt + played)
    }

    /// What a rep covers, and the loop it was played over: the whole
    /// song, a section of either song, a plain loop, or the click alone.
    private mutating func coverage() -> (RepCoverage, RepLoop?) {
        switch Int.random(in: 0..<10, using: &generator) {
        case 0..<5: return (.wholeSong, nil)
        case 5, 6:
            let part = pick(sections.values.flatMap { $0 })
            return (.section(id: part.id, name: part.name), RepLoop(seconds: part.range, leeway: 1))
        case 7, 8: return (.loop, chance(0.7) ? Self.riff : Self.otherLoop)
        default: return (.clickAlone, nil)
        }
    }

    private mutating func keepRunThrough() throws {
        let reviews = sessions.flatMap(\.orderedSteps).filter {
            $0.kind == .review && !$0.orderedReps.isEmpty
        }
        guard !reviews.isEmpty else { return }
        let step = pick(reviews)
        guard let run = step.orderedReps.first else { return }
        let part = step.song.flatMap { chance(0.3) ? pickPart(of: $0) : nil }
        let rating = ReviewRun.Rating(
            kind: pick(ReviewRun.Kind.allCases),
            part: part.map { ReviewRun.Part(id: $0.id, name: $0.name) },
            ending: pick(ReviewRun.Ending.allCases))
        try journal.keepRunThrough(rating, ofRunAt: run.playedAt, in: step)
    }

    /// Keeps a review's last rep as a run once more, which no fold reads.
    private mutating func keepOnceMore() throws {
        let reviews = sessions.flatMap(\.orderedSteps).filter { $0.kind == .review }
        guard !reviews.isEmpty else { return }
        try journal.keepOnceMore(in: pick(reviews))
    }

    private mutating func changeStep() throws {
        guard !sessions.isEmpty else { return }
        let session = pick(sessions)
        let step = pick(session.orderedSteps)
        let item: PracticeItem? =
            switch step.kind {
            case .review: .song(pick(readySongs))
            case .song, .eyesClosed:
                session.songID.flatMap { pickPart(of: $0) }.map { .section(id: $0.id) }
            default: nil
            }
        try journal.change(stepAt: step.order, of: session, to: item)
    }

    private mutating func end() throws {
        let open = sessions.filter { $0.endedAt == nil }
        guard !open.isEmpty else { return }
        let session = pick(open)
        try journal.end(
            session, as: pick(PracticeSession.Ending.allCases),
            at: session.startedAt + (lastPlayed[session.id] ?? 0) + 30,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: []))
    }

    private mutating func endUnfinished() throws {
        let cutoff =
            Self.firstDay + Double(Int.random(in: 0..<(3 * 24), using: &generator)) * 3_600
        try journal.endUnfinishedSessions(startedBefore: cutoff)
    }

    /// Saves the riff's loop of Song A as a section, once, and marks a
    /// person's runs over it as that section's. The riff is the journal's
    /// own, read back from it rather than from a note of the history's.
    private mutating func saveRiff() async throws {
        let riff =
            try journal.sections(of: Self.songA).all.first { $0.name == "Riff" }?.id
            ?? journal.section(SongSection(name: "Riff", start: 62, end: 68), of: Self.songA)
        try await journal.markLoopRuns(
            over: 62...68, ofSong: Self.songA, for: pick(people), asSection: riff)
    }

    private mutating func setStatus() throws {
        try journal.setStatus(
            pick(SongProgress.Status.allCases), of: pick(readySongs), for: pick(people),
            at: Self.firstDay + Double(Int.random(in: 0..<(3 * 24), using: &generator)) * 3_600)
    }

    /// Renames Song A's verse, or retires its chorus, a section history
    /// may name.
    private mutating func changeSections() throws {
        var current = try journal.sections(of: Self.songA)
        if chance(0.5), let chorus = sections[Self.songA]?.first(where: { $0.name == "Chorus" }) {
            current.remove(chorus.id)
            sections[Self.songA]?.removeAll { $0.id == chorus.id }
        } else if var verse = current.all.first(where: { $0.name.hasPrefix("Verse") }) {
            verse.name = verse.name == "Verse" ? "Verse 1" : "Verse"
            current.update(verse)
        }
        try journal.setSections(current, of: Self.songA)
    }

    private mutating func trashOrPutBack() throws {
        if songBInTrash {
            try journal.putBack(Self.songB)
        } else {
            try journal.moveToTrash(Self.songB, to: URL(filePath: "/Trash/Song B"))
        }
        songBInTrash.toggle()
    }
}

/// A history's choices, each from its generator.
extension RandomHistory {
    private var readySongs: [SongID] { songBInTrash ? [Self.songA] : [Self.songA, Self.songB] }

    private mutating func chance(_ probability: Double) -> Bool {
        Double.random(in: 0..<1, using: &generator) < probability
    }

    private mutating func pick<Element>(_ elements: [Element]) -> Element {
        elements[Int.random(in: elements.indices, using: &generator)]
    }

    private mutating func pickPart(of song: SongID) -> SongSection? {
        let parts = sections[song] ?? []
        return parts.isEmpty ? nil : pick(parts)
    }
}

/// A history's writes the store refuses, made again.
extension RandomHistory {
    /// The writes a history may have the store refuse, then make again or
    /// leave: starting a session, keeping a rep, rating a run through,
    /// saving the riff, starting a quiz and keeping an answer. Each may
    /// insert source rows, which a write rolled back must leave in no
    /// link, and most change rows in place too, as one kept after its
    /// session or quiz ended refolds its day. Two insert no source rows:
    /// rating a run already rated, and saving the riff once it is saved.
    /// They change source rows in place, and may refold derived ones. The
    /// other writes are never refused. Most change only source rows, and
    /// the iOS 26.5 simulator, which stands in for macOS 27.0.x, keeps a
    /// rolled-back change in hand where macOS undoes it, so it might fail
    /// a history refusing them on that alone. That is untried; the changes
    /// in place of the writes refused here pass there.
    private static let writesRefused: [Write] = [
        { try $0.start() }, { try $0.recordRep() }, { try $0.keepRunThrough() },
        { try await $0.saveRiff() }, { try $0.startQuiz() }, { try $0.answer() },
    ]

    /// A write whose save the store refuses, then as often as not made
    /// again as it was, as Try Again makes it: the same choices, from the
    /// history as it was and the journal as the rollback left it.
    /// Otherwise the history goes on without it, the writes after it
    /// reading what it rolled back.
    private mutating func refuseAWrite() async throws {
        let write = pick(Self.writesRefused)
        let again = chance(0.5)
        let before = self
        guard try await refused(write) else { return }
        self = before
        if again { try await write(&self) }
    }

    /// Makes `write` with its save refused: whether it was, as a write
    /// that changes nothing saves nothing.
    private mutating func refused(_ write: Write) async throws -> Bool {
        store.refuses = true
        defer { store.refuses = false }
        do {
            try await write(&self)
            return false
        } catch Journal.Failure.notSaved {
            return true
        }
    }
}

/// A history's quiz writes.
extension RandomHistory {
    /// The questions a quiz asks, and the topics they're asked in: one
    /// the quiz no longer names among them, as a rank past Expert is.
    private static let questions = ["fret-e", "key-g", "circle-d", "chord-am"]
    private static let topics = QuizTopic.allCases.map(\.rawValue) + ["retired"]

    /// Starts a person's quiz on one of the three days, unless they took
    /// that day's.
    private mutating func startQuiz() throws {
        let start =
            Self.firstDay + Double(Int.random(in: 0..<(3 * 24), using: &generator)) * 3_600
        let quiz = try journal.startQuiz(
            for: pick(people), at: start, calendar: pick(Self.calendars))
        if let quiz { quizzes.append(quiz) }
    }

    /// Keeps an answer at a quiz's next place, at a rank from Beginner to
    /// one past Expert.
    private mutating func answer() throws {
        guard !quizzes.isEmpty else { return }
        let quiz = pick(quizzes)
        let order = answersKept[quiz.id, default: 0]
        answersKept[quiz.id] = order + 1
        let answer = QuizDay.Answer(
            order: order, questionID: pick(Self.questions), topic: pick(Self.topics),
            rank: Int.random(in: 1...6, using: &generator), outcome: pick(QuizOutcome.allCases),
            choice: "", seconds: 4)
        try journal.record(answer, in: quiz)
    }

    private mutating func endQuiz() throws {
        let open = quizzes.filter { $0.state == .running }
        guard !open.isEmpty else { return }
        let quiz = pick(open)
        try journal.endQuiz(quiz, early: chance(0.3), at: quiz.startedAt + 300)
    }

    /// Ends a person's quizzes of the days before one, as the app's next
    /// open does.
    private mutating func endUnfinishedQuizzes() throws {
        let date = Self.firstDay + Double(Int.random(in: 0..<(4 * 24), using: &generator)) * 3_600
        try journal.endUnfinishedQuizzes(
            for: pick(people), before: date, calendar: pick(Self.calendars))
    }
}

/// A history's reviews, as kept and as the shipped reader reads them.
extension RandomHistory {
    /// When `person`'s songs in Can play were last reviewed whole, and
    /// how many of those reviews stopped in a row, as their progress
    /// keeps it.
    func keptReviews(of person: Person) throws -> [SongID: ReviewFacts] {
        let canPlay = try journal.songPlaces(for: person).canPlayDates
        return try journal.reviewFacts(of: person).filter { canPlay[$0.key] != nil }
    }

    /// The same, as the shipped reader of a song's runs through says it,
    /// since the song came into Can play: every session's runs, so all
    /// have ended.
    func shippedReviews(of person: Person) throws -> [SongID: ReviewFacts] {
        var reviews: [SongID: ReviewFacts] = [:]
        for (song, since) in try journal.songPlaces(for: person).canPlayDates {
            let read = try journal.reviews(
                ofSong: song, for: person, since: since, before: .distantFuture)
            reviews[song] = ReviewFacts(
                lastWholeReviewAt: read.lastReviewed, stoppedInARow: read.stoppedInARow)
        }
        return reviews
    }
}

/// A history read as Progress charts it.
extension RandomHistory {
    /// `person`'s lines as Progress charts them from their day summaries.
    func summarizedLines(of person: Person) async throws -> ChartedLines {
        let read = try await journal.tempoChartRead(
            of: person, from: Self.daysRead.start, canPlay: [:], asOf: Self.daysRead.end,
            coldRunDaysToPass: 3, calendar: Self.calendar)
        return ChartedLines(held: read.held, coldRuns: read.coldRuns)
    }

    /// `person`'s lines as the shipped readers of the history say them,
    /// read from their sessions that ended: those a day summary holds.
    func shippedLines(of person: Person) -> ChartedLines {
        let ended = sessions.filter { $0.person.id == person.id && $0.endedAt != nil }
            .sorted { $0.startedAt < $1.startedAt }
        return ChartedLines(
            held: journal.heldTempoLines(
                of: ended, inARow: PracticeMethod.cleanInARow, calendar: Self.calendar),
            coldRuns: journal.coldRuns(of: ended, calendar: Self.calendar))
    }
}
