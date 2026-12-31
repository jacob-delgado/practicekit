import Coaching
import Foundation
import Journal
import PracticeVocabulary
import Testing

/// What "Are you getting better?" takes of one span's sessions
/// (docs/design.md, *Progress*), gathered slice by slice as the long read
/// hands them over.
@MainActor
struct GettingBetterSessionsTests {
    /// Monday, December 7, 2026, at 09:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_634_000)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// How a session's cold run went, if it has one.
    private enum ColdRun {
        case clean, missed, none
    }

    /// One person's practice of one song, found at 100 BPM.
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

        /// A session at `start` on the song: its cold run as `coldRun`
        /// says, then `reps` at `speed`, ended.
        func session(
            at start: Date, coldRun: ColdRun, reps: [Bool], speed: Double = 0.8
        ) throws -> PracticeSession {
            let session = try journal.startSession(
                for: person, song: song, steps: [(.song, 10)], at: start,
                calendar: GettingBetterSessionsTests.calendar)
            let step = try #require(session.orderedSteps.first)
            if coldRun != .none {
                try journal.recordRep(
                    clean: coldRun == .clean, coldRun: true, tempo: .song(speed: speed), in: step,
                    at: start + 30)
            }
            for (order, isClean) in reps.enumerated() {
                try journal.recordRep(
                    clean: isClean, coldRun: false, tempo: .song(speed: speed), in: step,
                    at: start + Double(order + 1) * 60)
            }
            try journal.end(
                session, as: .finished, at: start + 1_200,
                measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [600]))
            return session
        }
    }

    /// Each item's tempos held, a day each, oldest first.
    private static func tempos(_ facts: GettingBetterSessions) -> [PracticeItem: [Int]] {
        facts.heldEachDay.mapValues { days in days.sorted { $0.key < $1.key }.map(\.value) }
    }

    @Test func theSpansSessionsGiveTheMeasuresFacts() throws {
        // Arrange: Monday, a missed cold run, then five clean in a row at
        // 80 BPM; Tuesday, a clean cold run, then two of three clean; and
        // a session without a rep
        let ana = try Practicing()
        let fiveClean = Array(repeating: true, count: 5)
        let sessions = [
            try ana.session(at: Self.monday, coldRun: .missed, reps: fiveClean),
            try ana.session(at: Self.monday + 86_400, coldRun: .clean, reps: [true, false, true]),
            try ana.session(at: Self.monday + 2 * 86_400, coldRun: .none, reps: []),
        ]
        var facts = GettingBetterSessions()

        // Act
        facts.add(sessions, from: ana.journal)

        // Assert: Monday's tempo held, each played session's share clean
        // and each cold run, the empty session in neither
        #expect(Self.tempos(facts) == [.song(ana.song): [80]])
        #expect(facts.cleanShares == [1, 2.0 / 3])
        #expect(facts.coldRuns == [0, 1])
    }

    @Test func aSliceAtATimeGathersWhatAllAtOnceDoes() throws {
        // Arrange: two sessions on Monday, each holding a tempo, the
        // faster the day's, and one on Tuesday
        let ana = try Practicing()
        let fiveClean = Array(repeating: true, count: 5)
        let sessions = [
            try ana.session(at: Self.monday, coldRun: .missed, reps: fiveClean),
            try ana.session(at: Self.monday + 3_600, coldRun: .none, reps: fiveClean, speed: 0.9),
            try ana.session(at: Self.monday + 86_400, coldRun: .clean, reps: fiveClean + [false]),
        ]
        var atOnce = GettingBetterSessions()
        atOnce.add(sessions, from: ana.journal)
        var sliced = GettingBetterSessions()

        // Act: a session a slice, as the long read hands them over
        for session in sessions { sliced.add([session], from: ana.journal) }

        // Assert
        #expect(Self.tempos(sliced) == [.song(ana.song): [90, 80]])
        #expect(sliced.heldEachDay == atOnce.heldEachDay)
        #expect(sliced.cleanShares == atOnce.cleanShares)
        #expect(sliced.coldRuns == atOnce.coldRuns)
    }
}
