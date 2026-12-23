import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The tempo each of a report's sessions began from
/// (``Journal/lastHeldTempos(for:onDaysIn:calendar:)``): what the whole
/// history before it held, as Progress's lines hold it, though only the
/// report's days are read, and what came before them from the day
/// summaries. On seeded histories of sittings that hold a tempo or miss,
/// read from each of their days: a sitting's earlier ones on its day,
/// those begun at the same moment, those of time zones either side of
/// the date line, and its days before, among them.
@MainActor
struct StartingTemposTests {
    private static let songA = SongID()
    private static let songB = SongID()
    /// Midnight, UTC, on the first day of these tests.
    private static let firstDay = Date(timeIntervalSince1970: 1_796_083_200)
    private static let dayCount = 5

    private static var calendar: Calendar { zone("UTC") }

    private nonisolated static func zone(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
        return calendar
    }

    /// The time zones sittings begin in: the readers', and either side of
    /// the date line.
    private static let zones = ["UTC", "Pacific/Kiritimati", "Pacific/Pago_Pago"].map {
        zone($0)
    }

    /// Sam's seeded sittings on two songs over the days: each begun at an
    /// hour in a time zone, five clean at a tempo, or with a miss among
    /// them, which holds none; some begun at the same moment as the one
    /// before.
    private static func history(seed: UInt64) throws -> (Journal, Person) {
        var generator = SeededGenerator(seed: seed)
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var start = firstDay
        for _ in 0..<14 {
            if Int.random(in: 0..<5, using: &generator) > 0 {
                start =
                    firstDay + Double(Int.random(in: 0..<dayCount, using: &generator)) * 86_400
                    + Double(Int.random(in: 0..<24, using: &generator)) * 3_600
            }
            let session = try journal.startSession(
                for: sam, song: [songA, songB].randomElement(using: &generator) ?? songA,
                steps: [(.song, 40)], at: start,
                calendar: zones.randomElement(using: &generator) ?? calendar)
            let step = try #require(session.orderedSteps.first)
            let speed = Double(Int.random(in: 6...10, using: &generator)) / 10
            let missed = Int.random(in: 0..<8, using: &generator)
            for rep in 0..<5 {
                try journal.recordRep(
                    clean: rep != missed, coldRun: false, tempo: .song(speed: speed), in: step,
                    at: start + Double(rep + 1) * 60)
            }
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        return (journal, sam)
    }

    /// The tempo each of `person`'s sessions on the days of `interval`
    /// began from, as their history says it: the whole song's latest day
    /// held among the sessions begun before it, by day, then moment.
    private static func heldBefore(
        _ person: Person, onDaysIn interval: DateInterval, in journal: Journal
    ) throws -> [UUID: Int] {
        let ended = try journal.sessions(
            for: person, onDaysIn: DateInterval(start: .distantPast, end: .distantFuture),
            calendar: calendar)
        let wanted = DayNumber.rawValues(beginningIn: interval, in: calendar)
        var tempos: [UUID: Int] = [:]
        for session in ended where wanted.contains(session.day.rawValue) {
            let before = ended.filter {
                ($0.day, $0.startedAt) < (session.day, session.startedAt)
            }
            let lines = journal.heldTempoLines(
                of: before, inARow: PracticeMethod.cleanInARow, calendar: calendar)
            tempos[session.id] = session.songID.flatMap { lines.songs[$0]?.last?.bpm }
        }
        return tempos
    }

    @Test(arguments: 0..<UInt64(12))
    func eachSessionStartsFromWhatItsHistoryHeld(seed: UInt64) throws {
        // Arrange
        let (journal, sam) = try Self.history(seed: seed)
        let end = Self.firstDay + Double(Self.dayCount + 1) * 86_400
        let intervals = (-1..<Self.dayCount).map {
            DateInterval(start: Self.firstDay + Double($0) * 86_400, end: end)
        }

        // Act
        let tempos = try intervals.map {
            try journal.lastHeldTempos(for: sam, onDaysIn: $0, calendar: Self.calendar)
        }

        // Assert
        #expect(
            try tempos == intervals.map { try Self.heldBefore(sam, onDaysIn: $0, in: journal) })
        #expect(tempos.contains { !$0.values.isEmpty })
    }
}
