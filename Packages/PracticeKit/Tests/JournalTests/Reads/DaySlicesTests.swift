import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song the minutes in these tests are timed in.
private let theSong = SongID()

/// The long reads a span of days a slice (Progress's flash card answers,
/// chord changes' minutes and quiz ratings, and the Daily Quiz's earlier
/// scores): cancelled between slices, each fetches no slice more, and a
/// slice spans a day at least.
@MainActor
struct DaySlicesTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let dayLength: TimeInterval = 86_400

    /// Noon, `offset` days after the first.
    private static func noon(_ offset: Int) -> Date { noon + Double(offset) * dayLength }

    /// Every row ever, up to the eighth day after the first.
    private static let ever = DateInterval(start: .distantPast, end: noon(8))

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// The day `offset` days after the first.
    private static func day(_ offset: Int) -> DayNumber { DayNumber(noon(offset), in: calendar) }

    /// A read a span of days a slice, of rows kept each day.
    enum SlicedRead: CaseIterable {
        case cardAnswers, changeMinutes, quizScores, quizRatings
    }

    /// Who the rows are kept for, and what reads them.
    private struct Reading {
        let journal: Journal
        let person: Person
    }

    /// `read`'s rows, one each day after the first but the second and the
    /// fifth, for Sam.
    private static func rowsOnSixDays(for read: SlicedRead) throws -> Reading {
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in [0, 2, 3, 5, 6, 7] {
            switch read {
            case .cardAnswers:
                try journal.review(
                    card: "circle-G", wasRight: true, box: 2, for: sam, at: noon(offset))
            case .changeMinutes:
                try journal.recordChanges(
                    20, of: "G→D", in: theSong, for: sam, at: noon(offset))
            case .quizScores, .quizRatings:
                try quiz(on: offset, for: sam, in: journal)
            }
        }
        return Reading(journal: journal, person: sam)
    }

    /// One right answer kept on the quiz `offset` days after the first,
    /// ended.
    private static func quiz(on offset: Int, for person: Person, in journal: Journal) throws {
        let quiz = try #require(
            try journal.startQuiz(for: person, at: noon(offset), calendar: calendar))
        try journal.record(
            QuizDay.Answer(
                order: 0, questionID: "q", topic: QuizTopic.allCases[0].rawValue, rank: 1,
                outcome: .right, choice: "C", seconds: 5),
            in: quiz)
        try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
    }

    /// Reads `read`'s rows in `reading`, `daysASlice` days a slice, with
    /// `between` after each slice, each slice's rows fetched told to
    /// `fetched`.
    private static func run(
        _ read: SlicedRead, of reading: Reading, daysASlice: Int,
        between: () async throws -> Void, fetched: @escaping (Int) -> Void
    ) async throws {
        let (journal, sam) = (reading.journal, reading.person)
        switch read {
        case .cardAnswers:
            _ = try await journal.cardAnswers(
                for: sam, in: ever, daysASlice: daysASlice, between: between, fetched: fetched)
        case .changeMinutes:
            _ = try await journal.changeHistoryAtLength(
                for: sam, in: ever, daysASlice: daysASlice, between: between, fetched: fetched)
        case .quizScores:
            _ = try await journal.quizScores(
                of: sam, before: day(8), daysASlice: daysASlice, between: between,
                fetched: fetched)
        case .quizRatings:
            _ = try await journal.quizRatings(
                of: sam, from: day(0), daysASlice: daysASlice, between: between,
                fetched: fetched)
        }
    }

    /// The slices' rows fetched, counted across the read's task.
    @MainActor
    private final class Fetched {
        var counts: [Int] = []
    }

    /// A read given up between slices, for a newer one or the screen
    /// gone, checks before it fetches the next, so it fetches nothing
    /// more: one more slice was up to the slice's 25 ms of the main
    /// actor spent on rows nothing reads.
    @Test(arguments: SlicedRead.allCases)
    func aReadCancelledBetweenSlicesFetchesNoMore(_ read: SlicedRead) async throws {
        // Arrange
        let reading = try Self.rowsOnSixDays(for: read)
        let fetched = Fetched()

        // Act: three days a slice, its task cancelled after the first
        let task = Task {
            try await Self.run(
                read, of: reading, daysASlice: 3,
                between: { withUnsafeCurrentTask { $0?.cancel() } },
                fetched: { fetched.counts.append($0) })
        }
        let result = await task.result

        // Assert: the first slice's two days, and no other
        #expect(fetched.counts == [2])
        #expect(throws: CancellationError.self) { try result.get() }
    }

    /// A read given up in the turn after its last slice gives up there,
    /// before its caller works out anything from what it read.
    @Test(arguments: SlicedRead.allCases)
    func aReadCancelledAfterItsLastSliceGivesUp(_ read: SlicedRead) async throws {
        // Arrange
        let reading = try Self.rowsOnSixDays(for: read)
        let fetched = Fetched()

        // Act: every day in one slice, its task cancelled after it
        let task = Task {
            try await Self.run(
                read, of: reading, daysASlice: 8,
                between: { withUnsafeCurrentTask { $0?.cancel() } },
                fetched: { fetched.counts.append($0) })
        }
        let result = await task.result

        // Assert: the one slice read, then given up
        #expect(fetched.counts == [6])
        #expect(throws: CancellationError.self) { try result.get() }
    }

    /// A slice of no days would never move on: a read asked for one
    /// stops the app at once, a mistake in the code, never a hang.
    @Test func aSliceOfNoDaysIsRefused() async {
        // Act & Assert
        await #expect(processExitsWith: .failure) {
            try await Self.readNoDaysASlice(.quizScores)
        }
        await #expect(processExitsWith: .failure) {
            try await Self.readNoDaysASlice(.cardAnswers)
        }
    }

    /// `read` asked for slices of no days, over rows kept on six days.
    private static func readNoDaysASlice(_ read: SlicedRead) async throws {
        try await run(
            read, of: try rowsOnSixDays(for: read), daysASlice: 0, between: {}, fetched: { _ in })
    }
}
