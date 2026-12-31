import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song the minutes in these tests are timed in.
private let theSong = SongID()

/// A person's timed minutes of chord changes over a long time, read a
/// span of days a slice, as Progress's All reads every one of a decade.
@MainActor
struct ChangeHistoryReadTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let dayLength: TimeInterval = 86_400

    /// Noon, `offset` days after the first.
    private static func noon(_ offset: Int) -> Date { noon + Double(offset) * dayLength }

    /// Every minute ever, up to the eighth day after the first.
    private static let ever = DateInterval(start: .distantPast, end: noon(8))

    /// A minute of G→D timed at noon, `offset` days after the first.
    private static func minute(on offset: Int, for person: Person, in journal: Journal) throws {
        try journal.recordChanges(20, of: "G→D", in: theSong, for: person, at: noon(offset))
    }

    @Test func eachSliceFetchesOnlyTheMinutesOfItsSpan() async throws {
        // Arrange: a minute each day but the second and the fifth
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in [0, 2, 3, 5, 6, 7] { try Self.minute(on: offset, for: sam, in: journal) }
        var fetched: [Int] = []

        // Act: every minute ever, three days a slice
        let minutes = try await journal.changeHistoryAtLength(
            for: sam, in: Self.ever, daysASlice: 3, between: {},
            fetched: { fetched.append($0) })

        // Assert: from the first minute, its day and the next two's, then
        // the next three days', then the rest; every minute, oldest first
        #expect(fetched == [2, 2, 2])
        #expect(minutes.map(\.at) == [0, 2, 3, 5, 6, 7].map(Self.noon))
    }

    /// Between slices the main actor runs anything else, a minute timed
    /// among it: each slice reads its span as it is then, so a minute
    /// timed meanwhile in a span still to come is read, and one in a
    /// span read already isn't.
    @Test func eachSliceReadsItsOwnSpanAsItIsThen() async throws {
        // Arrange: a minute each day but the second and the fifth
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in [0, 2, 3, 5, 6, 7] { try Self.minute(on: offset, for: sam, in: journal) }
        var slices = 0

        // Act: three days a slice; after the first, the second and the
        // fifth days' minutes are timed
        let minutes = try await journal.changeHistoryAtLength(
            for: sam, in: Self.ever, daysASlice: 3,
            between: {
                slices += 1
                guard slices == 1 else { return }
                for offset in [1, 4] { try Self.minute(on: offset, for: sam, in: journal) }
            })

        // Assert: the fifth day's, in the second slice, but not the
        // second's, in the first, read before it was timed
        #expect(minutes.map(\.at) == [0, 2, 3, 4, 5, 6, 7].map(Self.noon))
        #expect(slices == 3)
    }

    @Test func noMinuteYetIsNoSlice() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var fetched: [Int] = []

        // Act
        let minutes = try await journal.changeHistoryAtLength(
            for: sam, in: Self.ever, between: {}, fetched: { fetched.append($0) })

        // Assert
        #expect(minutes.isEmpty)
        #expect(fetched.isEmpty)
    }
}
