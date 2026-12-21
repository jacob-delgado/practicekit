import Foundation
import Journal
import Testing

/// A person's scales read for the scale path: each as its progress says,
/// with only its newest runs from memory.
@MainActor
struct ScaleFactsTests {
    private static let gate: Set<String> = ["one", "two", "eyesClosed"]
    private static let monday = Date(timeIntervalSince1970: 1_796_000_000)

    /// `days` days after Monday.
    private static func day(_ days: Int) -> Date {
        monday + Double(days) * 86_400
    }

    /// Passes every part of `scaleID`'s gate for `person` on Monday.
    private static func pass(_ scaleID: String, for person: Person, in journal: Journal) throws {
        for part in gate {
            try journal.pass(part, of: scaleID, allParts: gate, for: person, at: monday)
        }
    }

    @Test func eachScaleIsAsItsProgressSaysWithOnlyItsNewestRuns() throws {
        // Arrange: Sam's Am-1 slipped on day 3, its first part passed again
        // on day 5, then played from memory twelve times; his G-1 slipped
        // on day 2, its second part not passed again, then played five
        // times; Alex played Am-1 later than any of Sam's runs
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for scale in ["Am-1", "G-1"] { try Self.pass(scale, for: sam, in: journal) }
        try Self.pass("Am-1", for: alex, in: journal)
        try journal.recordSlip(of: "Am-1", relearning: "one", for: sam, at: Self.day(3))
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.day(5))
        for day in 6..<18 {
            try journal.recordColdRun(of: "Am-1", clean: day % 3 != 0, for: sam, at: Self.day(day))
        }
        try journal.recordSlip(of: "G-1", relearning: "two", for: sam, at: Self.day(2))
        for day in 6..<11 {
            try journal.recordColdRun(of: "G-1", clean: true, for: sam, at: Self.day(day))
        }
        try journal.recordColdRun(of: "Am-1", clean: false, for: alex, at: Self.day(20))

        // Act
        let facts = try journal.scaleFacts(for: sam, newestRuns: 2)

        // Assert: what the whole progress says, and its two newest runs
        let progress = try journal.scaleProgress(for: sam)
        let runs = try journal.scaleColdRuns(for: sam)
        #expect(facts.keys.sorted() == ["Am-1", "G-1"])
        for (scaleID, read) in facts {
            let whole = try #require(progress[scaleID])
            #expect(read.passedAt == whole.passedAt)
            #expect(read.reviewedAt == whole.reviewedAt)
            #expect(read.partsPassed == whole.partsPassed)
            #expect(read.newestRuns == Array((runs[scaleID] ?? []).suffix(2)))
        }
        #expect(facts["G-1"]?.partsPassed == ["one", "eyesClosed"])
    }

    @Test func aScaleNotPlayedFromMemoryHasNoRuns() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Act
        let facts = try journal.scaleFacts(for: sam, newestRuns: 2)

        // Assert
        let read = try #require(facts["Am-1"])
        #expect(read.newestRuns.isEmpty)
        #expect(read.reviewedAt == nil)
        #expect(read.partsPassed == ["one"])
    }
}
