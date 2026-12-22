import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary
import Testing

/// Today's momentum of the chosen song, from its recent sessions: getting
/// faster by its best clean runs, or with no tempo, by its passes.
struct RecentMomentumTests {
    /// 2026-12-07 09:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_634_000)
    private static let tempo = SongTempo(foundBPM: 100)
    private static let chorus = SectionID()

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A session on day `day` after Monday, of `steps`.
    private static func session(day: Int, _ steps: [StepFacts]) -> SessionFacts {
        let start = monday + Double(day) * 86_400
        return SessionFacts(
            id: UUID(), startedAt: start, day: DayNumber(start, in: calendar), song: SongID(),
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

    private static func momentum(_ sessions: [SessionFacts]) -> SongMomentum {
        SongMomentum(
            recent: sessions, at: tempo, sectionNames: [chorus: "Chorus"], rules: PracticeRules())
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
        let week = try #require(DayNumber(rawValue: monday.rawValue + 6))
        let practice = try journal.recentPractice(
            ofSong: song, for: person, days: monday...week, inARow: 5, calendar: Self.calendar)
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
        let sunday = DayNumber(try Self.december(13, at: 0, in: newYork), in: newYork)
        let practice = try journal.recentPractice(
            ofSong: song, for: person, days: monday...sunday, inARow: 5, calendar: newYork)

        // Act
        let momentum = SongMomentum(recent: practice, rules: PracticeRules())

        // Assert: six days no faster
        #expect(momentum == .stuck(StuckTempo(bpm: 60, section: nil)))
    }
}
