import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary
import Testing

/// What Progress shows of a range's sessions (docs/design.md,
/// *Progress*), gathered slice by slice as the long read hands them over.
@MainActor
struct RangeFiguresTests {
    /// Monday, December 7, 2026, at 09:00 UTC: the range's first day.
    private static let monday = Date(timeIntervalSince1970: 1_796_634_000)

    private static var calendar: Calendar { Self.calendar("GMT") }

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    /// A week from Monday's start.
    private static var week: DateInterval {
        DateInterval(start: calendar.startOfDay(for: monday), duration: 7 * 86_400)
    }

    /// One person's practice of one song.
    @MainActor
    private struct Practicing {
        let journal: Journal
        let person: Person
        let song: SongID

        /// Ana, on a song of the journal's, in a journal in memory.
        init() throws {
            song = SongID()
            journal = try Journal(storage: .inMemory)
            try journal.begin(
                FoundSong(
                    id: song, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID(),
                    foundTempoBPM: 100))
            try journal.finish(song)
            person = try journal.addPerson(named: "Ana", role: .student)
        }

        /// A 20-minute session at `start`, on the day `calendar` names: a
        /// missed cold run, then `clean` reps, its one step paced at 10
        /// minutes, felt as `feeling`.
        func session(
            at start: Date, clean: [Bool], feeling: PracticeSession.Feeling?,
            calendar: Calendar = RangeFiguresTests.calendar
        ) throws -> PracticeSession {
            let session = try journal.startSession(
                for: person, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
            let step = try #require(session.orderedSteps.first)
            try journal.recordRep(
                clean: false, coldRun: true, tempo: .song(speed: 0.8), in: step, at: start + 30)
            for (order, isClean) in clean.enumerated() {
                try journal.recordRep(
                    clean: isClean, coldRun: false, tempo: .song(speed: 0.8), in: step,
                    at: start + Double(order + 1) * 60)
            }
            try journal.end(
                session, as: .finished, at: start + 1_200,
                measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [600]))
            try journal.rate(session, feeling: feeling, note: "")
            return session
        }
    }

    @Test func theRangesSessionsGiveItsFigures() throws {
        // Arrange: a session the Sunday before the week, two in it
        let ana = try Practicing()
        let before = try ana.session(
            at: Self.monday - 86_400, clean: [true, true], feeling: .tooHard)
        let first = try ana.session(
            at: Self.monday, clean: [true, true, false, true], feeling: .aboutRight)
        let second = try ana.session(at: Self.monday + 86_400, clean: [false], feeling: nil)
        var figures = RangeFigures(span: Self.week, calendar: Self.calendar)

        // Act: in two slices, as the long read hands them over
        figures.add([before, first], from: ana.journal)
        figures.add([second], from: ana.journal)

        // Assert: the week's two sessions
        let monday = DayNumber(Self.monday, in: Self.calendar)
        #expect(figures.count == 2)
        #expect(figures.feelings.map(\.feeling) == [.aboutRight])
        #expect(figures.clean.map(\.share) == [0.75, 0])
        #expect(figures.days[monday]?.seconds == 1_200)
        #expect(figures.days[monday]?.plannedMinutes == 10)
        #expect(figures.days.count == 2)
        #expect(figures.reps.count == 7)
        #expect(figures.reps.filter(\.isColdRun).count == 2)
        #expect(figures.itemReps.count == 5)
        #expect(figures.itemReps.allSatisfy { $0.item == .song(ana.song) })
        #expect(figures.paced.count == 2)
    }

    @Test func theRangesStepsOnTimeCountItsSessionsOnly() throws {
        // Arrange: two sessions the week before, two in the week
        let ana = try Practicing()
        let sessions = try [-8, -1, 0, 2].map {
            try ana.session(
                at: Self.monday + Double($0) * 86_400, clean: [true], feeling: nil)
        }
        var figures = RangeFigures(span: Self.week, calendar: Self.calendar)

        // Act
        figures.add(sessions, from: ana.journal)

        // Assert
        #expect(figures.paced.count == 2)
    }

    @Test func eachRepCountsOnceInOrderAndALoopsRepsForNoItem() throws {
        // Arrange: a song step with a cold run and a rep over a plain loop,
        // then a scale step on no one scale
        let ana = try Practicing()
        let session = try ana.journal.startSession(
            for: ana.person, song: ana.song, steps: [(.song, 10), (.scale, 5)], at: Self.monday,
            calendar: Self.calendar)
        let song = try #require(session.orderedSteps.first)
        let scale = try #require(session.orderedSteps.last)
        let at = (1...6).map { Self.monday + Double($0 * 10) }
        try ana.journal.recordRep(
            clean: false, coldRun: true, tempo: .unmeasured, in: song, at: at[0])
        try ana.journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: song, at: at[1])
        try ana.journal.recordRep(
            clean: false, coldRun: false, tempo: .unmeasured, covering: .loop,
            over: RepLoop(seconds: 30...40, leeway: 2), in: song, at: at[2])
        try ana.journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: song, at: at[3])
        try ana.journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: scale, at: at[4])
        try ana.journal.recordRep(
            clean: false, coldRun: false, tempo: .unmeasured, in: scale, at: at[5])
        try ana.journal.end(
            session, as: .finished, at: Self.monday + 900,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: []))
        var figures = RangeFigures(span: Self.week, calendar: Self.calendar)

        // Act
        figures.add([session], from: ana.journal)

        // Assert
        #expect(figures.reps.map(\.at) == at)
        #expect(figures.reps.map(\.isClean) == [false, true, false, true, true, false])
        #expect(figures.reps.map(\.isColdRun) == [true, false, false, false, false, false])
        #expect(figures.clean.map(\.share) == [0.6])
        #expect(figures.itemReps.map(\.at) == [at[1], at[3], at[4], at[5]])
        #expect(figures.itemReps.map(\.item) == [.song(ana.song), .song(ana.song), nil, nil])
    }

    @Test func aSessionPastMidnightCountsOnTheDayItBegan() throws {
        // Arrange: Ana lives in New York; she practiced in Los Angeles from
        // 11:40 PM the Sunday before the week, 2:40 AM Monday in New York,
        // and from 11:40 PM on Tuesday, 2:40 AM Wednesday there
        let ana = try Practicing()
        let losAngeles = Self.calendar("America/Los_Angeles")
        let sundayLate = Date(timeIntervalSince1970: 1_796_629_200)
        let tuesdayLate = Date(timeIntervalSince1970: 1_796_802_000)
        let sessions = try [sundayLate, tuesdayLate].map {
            try ana.session(at: $0, clean: [true], feeling: .aboutRight, calendar: losAngeles)
        }
        let mondayInNewYork = Date(timeIntervalSince1970: 1_796_619_600)
        var figures = RangeFigures(
            span: DateInterval(start: mondayInNewYork, duration: 7 * 86_400),
            calendar: Self.calendar("America/New_York"))

        // Act
        figures.add(sessions, from: ana.journal)

        // Assert: Tuesday's alone, on Tuesday, its reps too
        let tuesday = DayNumber(tuesdayLate, in: losAngeles)
        #expect(figures.count == 1)
        #expect(Array(figures.days.keys) == [tuesday])
        #expect(figures.feelings.map(\.day) == [tuesday])
        #expect(figures.reps.map(\.day) == [tuesday, tuesday])
    }
}
