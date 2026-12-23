import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary
import Testing

/// Today's momentum of the chosen song, from its recent days as their
/// summaries keep them: getting faster by its best clean runs, or with no
/// tempo, by its passes, over the days it was practiced.
struct RecentMomentumTests {
    /// 2026-12-07 09:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_634_000)
    private static let tempo = SongTempo(foundBPM: 100)
    private static let chorus = SectionID()
    private static let song = SongID()

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A session on day `day` after Monday, of `steps`.
    private static func session(day: Int, _ steps: [StepFacts]) -> SessionFacts {
        let start = monday + Double(day) * 86_400
        return SessionFacts(
            id: UUID(), startedAt: start, day: DayNumber(start, in: calendar), song: song,
            steps: steps)
    }

    /// A step of `step` with `count` reps clean or not at `speed`, over
    /// `section` or the whole song.
    private static func step(
        _ step: MethodStep = .song, count: Int = 5, clean: Bool = true, speed: Double?,
        over section: SectionID? = nil
    ) -> StepFacts {
        let rep = RepFacts(
            songSpeed: speed, metronomeBPM: step.kind.playsSong ? nil : 80, isClean: clean,
            playedAt: monday, coverage: section == nil ? .song : .section,
            coveredSection: section)
        return StepFacts(step: step, reps: Array(repeating: rep, count: count))
    }

    /// The momentum of `sessions`, as their day summaries keep them.
    private static func momentum(_ sessions: [SessionFacts]) -> SongMomentum {
        SongMomentum(
            recent: DaySummaryFold.fold(sessions, runs: [], inARow: PracticeMethod.cleanInARow),
            at: tempo, sectionNames: [chorus: "Chorus"], rules: PracticeRules())
    }

    @Test func aSongGettingFasterIsMoving() {
        // Arrange: a clean run each day, faster each day
        let sessions = (0..<6).map {
            Self.session(day: $0, [Self.step(speed: 0.7 + 0.02 * Double($0))])
        }

        // Act
        let momentum = Self.momentum(sessions)

        // Assert
        #expect(momentum == .moving)
    }

    @Test func aSongNoFasterForTheStuckDaysIsStuckAtItsBestCleanRunColdOrNot() {
        // Arrange: six days at 80, the first day's best a clean cold run
        var first = Self.step(speed: 0.8)
        first.reps[0] = RepFacts(
            songSpeed: 0.8, isClean: true, isColdRun: true, playedAt: Self.monday, coverage: .song)
        let sessions =
            [Self.session(day: 0, [first])]
            + (1..<6).map { Self.session(day: $0, [Self.step(speed: 0.8)]) }

        // Act
        let momentum = Self.momentum(sessions)

        // Assert
        #expect(momentum == .stuck(StuckTempo(bpm: 80, section: nil)))
    }

    @Test func aSectionAloneNoFasterIsStuckNamedForIt() {
        // Arrange: six days of the chorus alone at 60
        let sessions = (0..<6).map {
            Self.session(day: $0, [Self.step(speed: 0.6, over: Self.chorus)])
        }

        // Act
        let momentum = Self.momentum(sessions)

        // Assert
        #expect(
            momentum == .stuck(StuckTempo(bpm: 60, section: .init(id: Self.chorus, name: "Chorus")))
        )
    }

    @Test func withNoTempoOnlyAPassOfTheSongsOwnStepsKeepsItMoving() {
        // Arrange: five days unmeasured without a pass; the same with a
        // scale step passed on the fifth; and with the song's step passed
        let missed = (0..<5).map { Self.session(day: $0, [Self.step(clean: false, speed: nil)]) }
        var scalePassed = missed
        scalePassed[4].steps.append(Self.step(.scale, speed: nil))
        var songPassed = missed
        songPassed[4].steps.append(Self.step(speed: nil))

        // Act
        let momenta = [missed, scalePassed, songPassed].map(Self.momentum)

        // Assert: a scale's pass says nothing of the song
        #expect(momenta == [.stuck(nil), .stuck(nil), .moving])
    }

    @Test @MainActor func fromTheJournalItReadsAtTheSongsTempoNowAndNamesItsSections() throws {
        // Arrange: six days of the chorus alone at 60% of a song confirmed
        // at 120 BPM, the chorus renamed Hook since
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(
            FoundSong(
                id: song, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: 100))
        try journal.finish(song)
        try journal.confirmTempo(120, ofSong: song)
        let chorus = SongSection(name: "Chorus", start: 0, end: 10)
        try journal.setSections(SongSections([chorus]), of: song)
        let person = try journal.addPerson(named: "Ana", role: .student)
        for day in 0..<6 {
            let start = Self.monday + Double(day) * 86_400
            let session = try journal.startSession(
                for: person, song: song, steps: [(.song, 10)], at: start, calendar: Self.calendar)
            let step = try #require(session.orderedSteps.first)
            for rep in 1...5 {
                try journal.recordRep(
                    clean: true, coldRun: false, tempo: .song(speed: 0.6),
                    covering: .section(id: chorus.id, name: "Chorus"), in: step,
                    at: start + Double(rep) * 60)
            }
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        var hook = chorus
        hook.name = "Hook"
        try journal.setSections(SongSections([hook]), of: song)

        // Act
        let monday = DayNumber(Self.monday, in: Self.calendar)
        let practice = try journal.recentPractice(
            ofSong: song, for: person, from: monday, calendar: Self.calendar)
        let momentum = SongMomentum(recent: practice, rules: PracticeRules())

        // Assert
        #expect(
            momentum == .stuck(StuckTempo(bpm: 72, section: .init(id: chorus.id, name: "Hook"))))
    }

    /// `hour`:00 on December `day`, 2026, in `calendar`.
    private static func december(_ day: Int, at hour: Int, in calendar: Calendar) throws -> Date {
        try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)))
    }

    @Test @MainActor func eachSessionCountsOnTheDayItBeganWhereverItIsRead() throws {
        // Arrange: six days of the whole song at 60%, read in New York:
        // five at 18:00 there, Monday to Friday, then Saturday's at 07:00
        // in Tokyo, 17:00 Friday in New York
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        var tokyo = newYork
        tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let begun =
            try (7...11).map { (try Self.december($0, at: 18, in: newYork), newYork) }
            + [(try Self.december(12, at: 7, in: tokyo), tokyo)]
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(
            FoundSong(
                id: song, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: 100))
        try journal.finish(song)
        let person = try journal.addPerson(named: "Ana", role: .student)
        for (start, calendar) in begun {
            let session = try journal.startSession(
                for: person, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
            let step = try #require(session.orderedSteps.first)
            for rep in 1...5 {
                try journal.recordRep(
                    clean: true, coldRun: false, tempo: .song(speed: 0.6), in: step,
                    at: start + Double(rep) * 60)
            }
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        let monday = DayNumber(try Self.december(7, at: 0, in: newYork), in: newYork)
        let practice = try journal.recentPractice(
            ofSong: song, for: person, from: monday, calendar: newYork)

        // Act
        let momentum = SongMomentum(recent: practice, rules: PracticeRules())

        // Assert: six days no faster
        #expect(momentum == .stuck(StuckTempo(bpm: 60, section: nil)))
    }
    /// A sitting with the song that marked no rep in a step that plays
    /// it in its own session.
    enum NoPractice: String, CaseIterable, CustomTestStringConvertible {
        case tuneOnly, scalesOnly, hearItOnly, unmarked, reviewOnly

        var testDescription: String { rawValue }
    }

    @Test(arguments: NoPractice.allCases)
    @MainActor func aSittingThatPracticedNoneOfTheSongIsNoDayOfIt(_ sitting: NoPractice) throws {
        // Arrange: two days of the whole song, faster on the second, then
        // six days of `sitting` with it
        let (journal, person) = try Self.journalWithASong()
        for (day, speed) in [(0, 0.7), (1, 0.72)] {
            try Self.sit(by: person, on: day, [(.song, 10)], in: journal) { step, start in
                try Self.play(PracticeMethod.cleanInARow, at: speed, in: step, from: start, journal)
            }
        }
        for day in 2..<8 {
            try Self.sit(sitting, by: person, on: day, in: journal)
        }

        // Act
        let momentum = try Self.momentum(of: person, in: journal)

        // Assert: still moving, by its two days
        #expect(momentum == .moving)
    }

    @Test @MainActor func aDayOfOnlyMissesIsADayNoFaster() throws {
        // Arrange: two days of the whole song, faster on the second, then
        // five days of misses
        let (journal, person) = try Self.journalWithASong()
        for (day, speed) in [(0, 0.7), (1, 0.72)] {
            try Self.sit(by: person, on: day, [(.song, 10)], in: journal) { step, start in
                try Self.play(PracticeMethod.cleanInARow, at: speed, in: step, from: start, journal)
            }
        }
        for day in 2..<7 {
            try Self.sit(by: person, on: day, [(.song, 10)], in: journal) { step, start in
                try Self.play(3, at: 0.8, clean: false, in: step, from: start, journal)
            }
        }

        // Act
        let momentum = try Self.momentum(of: person, in: journal)

        // Assert: stuck where it was
        #expect(momentum == .stuck(StuckTempo(bpm: 72, section: nil)))
    }

    /// A journal knowing ``song`` at 100 BPM, and a person.
    @MainActor
    private static func journalWithASong() throws -> (Journal, Person) {
        let journal = try Journal(storage: .inMemory)
        try journal.begin(
            FoundSong(
                id: song, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: 100))
        try journal.finish(song)
        return (journal, try journal.addPerson(named: "Ana", role: .student))
    }

    /// `person`'s sitting with ``song`` on day `day` after Monday, of
    /// `steps`, its first step played by `play`, ended.
    @MainActor
    private static func sit(
        by person: Person, on day: Int, _ steps: [(step: MethodStep, minutes: Int)],
        in journal: Journal, play: (SessionStep, Date) throws -> Void = { _, _ in }
    ) throws {
        let start = monday + Double(day) * 86_400
        let session = try journal.startSession(
            for: person, song: song, steps: steps, at: start, calendar: calendar)
        try play(try #require(session.orderedSteps.first), start)
        try journal.finish(session, at: start + 1_200, pausedSeconds: 0)
    }

    /// `person`'s `sitting` with ``song`` on day `day` after Monday.
    @MainActor
    private static func sit(
        _ sitting: NoPractice, by person: Person, on day: Int, in journal: Journal
    ) throws {
        switch sitting {
        case .tuneOnly:
            try sit(by: person, on: day, [(.tune, 5)], in: journal)
        case .scalesOnly:
            try sit(by: person, on: day, [(.scale, 10)], in: journal) { step, start in
                try journal.recordRep(
                    clean: true, coldRun: false, tempo: .metronome(bpm: 90), in: step,
                    at: start + 60)
            }
        case .hearItOnly:
            try sit(by: person, on: day, [(.hearIt, 5)], in: journal)
        case .unmarked:
            try sit(by: person, on: day, [(.song, 10)], in: journal)
        case .reviewOnly:
            let start = monday + Double(day) * 86_400
            let session = try journal.startSession(
                for: person, song: song,
                steps: [SessionStep.Plan(step: .review, minutes: 10, item: .song(song))],
                at: start, calendar: calendar)
            let step = try #require(session.orderedSteps.first)
            try play(1, at: 0.6, in: step, from: start, journal)
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: start + 60, in: step)
            try journal.finish(session, at: start + 1_200, pausedSeconds: 0)
        }
    }

    /// `count` reps at `speed`, clean or not, a minute apart from a minute
    /// after `start`, in `step`.
    @MainActor
    private static func play(
        _ count: Int, at speed: Double, clean: Bool = true, in step: SessionStep,
        from start: Date, _ journal: Journal
    ) throws {
        for rep in 1...count {
            try journal.recordRep(
                clean: clean, coldRun: false, tempo: .song(speed: speed), in: step,
                at: start + Double(rep) * 60)
        }
    }

    /// `person`'s momentum with ``song`` as Today reads it on Monday a
    /// fortnight on.
    @MainActor
    private static func momentum(of person: Person, in journal: Journal) throws -> SongMomentum {
        let today = DayNumber(monday + 14 * 86_400, in: calendar)
        let recent = try #require(PracticeMethod.recentWindow(endingOn: today))
        return SongMomentum(
            recent: try journal.recentPractice(
                ofSong: song, for: person, from: recent.lowerBound, calendar: calendar),
            rules: PracticeRules())
    }
}
