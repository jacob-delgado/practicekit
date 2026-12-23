import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// Seeded random histories of every write that changes what a day's
/// summaries or a song's reviews fold from, each kept through the
/// journal's own writes: the summaries and the review facts stay what a
/// fold of their sessions gives (the derived rules after every save and
/// at the end), and say what the shipped readers of the history say. A failing seed is named in the test's arguments, so
/// it replays as it failed. `JOURNAL_PROPERTY_SEEDS=500 just test` runs
/// that many seeds instead of the default few.
@MainActor
struct DaySummaryPropertyTests {
    /// The seeds run: `JOURNAL_PROPERTY_SEEDS` of them, or the default.
    nonisolated static let seeds: [UInt64] = {
        let count =
            ProcessInfo.processInfo.environment["JOURNAL_PROPERTY_SEEDS"]
            .flatMap { Int($0) } ?? 12
        return (0..<UInt64(max(count, 1))).map { $0 }
    }()

    @Test(arguments: seeds)
    func randomWritesKeepEachDaySummaryAsItsSessionsFold(seed: UInt64) throws {
        // Arrange
        var history = try RandomHistory(seed: seed)

        // Act: write at random
        try history.write(RandomHistory.writes)

        // Assert: summaries as shipped
        #expect(try history.journal.invariantViolations() == [])
        for person in history.people {
            #expect(try history.summarizedLines(of: person) == history.shippedLines(of: person))
        }

        // Act: end the rest, as the app's next open does
        try history.journal.endUnfinishedSessions(startedBefore: .distantFuture)

        // Assert: summaries and reviews as shipped
        #expect(try history.journal.invariantViolations() == [])
        for person in history.people {
            #expect(try history.summarizedLines(of: person) == history.shippedLines(of: person))
            #expect(try history.keptReviews(of: person) == history.shippedReviews(of: person))
        }
    }
}

/// A person's lines as Progress charts them: each day's held tempo and
/// fastest clean run, song by song and section by section, and each
/// song's cold runs.
struct ChartedLines: Equatable, CustomStringConvertible {
    /// A line's day: the song, the section or none for the whole song,
    /// and the day's start.
    struct Day: Hashable, CustomStringConvertible {
        let song: SongID
        let section: SectionID?
        let start: Date

        var description: String {
            let line = section.map { String($0.text.prefix(4)) } ?? "song"
            return "\(song.uuid.uuidString.prefix(4))/\(line)@\(start.timeIntervalSince1970)"
        }
    }

    var held: [Day: Int] = [:]
    var fastest: [Day: Int] = [:]
    var coldRuns: [SongID: [ColdRunPoint]] = [:]

    var description: String {
        func byDay(_ line: [Day: Int]) -> [(Day, Int)] {
            line.sorted { $0.key.description < $1.key.description }.map { ($0.key, $0.value) }
        }
        let cold = coldRuns.mapValues { $0.map(\.bpm) }
        return "held \(byDay(held)), fastest \(byDay(fastest)), cold \(cold)"
    }
}
