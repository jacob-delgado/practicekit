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

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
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

        /// A 20-minute session at `start`: a missed cold run, then `clean`
        /// reps, its one step paced at 10 minutes, felt as `feeling`.
        func session(
            at start: Date, clean: [Bool], feeling: PracticeSession.Feeling?
        ) throws -> PracticeSession {
            let session = try journal.startSession(
                for: person, song: song, steps: [(.song, 10)], at: start)
            let step = try #require(session.orderedSteps.first)
            try journal.recordRep(
                clean: false, coldRun: true, tempo: .song(speed: 0.8), in: step, at: start + 30)
            for (order, isClean) in clean.enumerated() {
                try journal.recordRep(
                    clean: isClean, coldRun: false, tempo: .song(speed: 0.8), in: step,
                    at: start + Double(order + 1) * 60)
            }
            try journal.end(
                session, as: .finished, at: start + 1_200, pausedSeconds: 0, stepSeconds: [600])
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
        let monday = Self.calendar.startOfDay(for: Self.monday)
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
}
