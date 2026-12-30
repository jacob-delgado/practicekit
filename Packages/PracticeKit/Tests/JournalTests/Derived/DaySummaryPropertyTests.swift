import Foundation
@_spi(DerivedFactsTesting) @_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// Seeded random histories of every write that changes what a day's
/// summaries, a song's reviews or a quiz day's standings fold from, each
/// kept through the journal's own writes: what is derived stays what a
/// fold of its rows gives (the derived rules after every save and at the
/// end), and says what the shipped readers of the history say; and so
/// does a rebuild's, with writes between its slices. A failing seed is
/// named in the test's arguments, so it replays as it failed. `JOURNAL_PROPERTY_SEEDS=500 just test` runs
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
    func randomWritesKeepEachDaySummaryAsItsSessionsFold(seed: UInt64) async throws {
        // Arrange
        var history = try RandomHistory(seed: seed)

        // Act: write at random
        try await history.write(RandomHistory.writes)

        // Assert: summaries as shipped
        #expect(try history.journal.invariantViolations() == [])
        for person in history.people {
            #expect(
                try await history.summarizedLines(of: person) == history.shippedLines(of: person))
        }

        // Act: end the rest, as the app's next open does
        try history.journal.endUnfinishedSessions(startedBefore: .distantFuture)

        // Assert: summaries and reviews as shipped
        #expect(try history.journal.invariantViolations() == [])
        for person in history.people {
            #expect(
                try await history.summarizedLines(of: person) == history.shippedLines(of: person))
            #expect(try history.keptReviews(of: person) == history.shippedReviews(of: person))
        }
    }

    /// A rebuild of Sam's rows, a session a slice, with random writes of
    /// either person's at each turn: each write recomputes what it
    /// touched, and each slice counts reviews on only where the slices
    /// before and the writes between leave it able to.
    @Test(arguments: seeds)
    func aRebuildWithRandomWritesBetweenItsSlicesEndsAsTheFoldsGive(seed: UInt64) async throws {
        // Arrange: Sam's rows built with other folds, and no check after
        // each save, which a rebuild's slices leave partway
        var history = try RandomHistory(seed: seed)
        try await history.write(RandomHistory.writes)
        let (journal, sam) = (history.journal, history.people[0])
        try journal.forgetDerivedFactsFingerprint(of: sam)
        journal.afterSaving = nil
        var turns = 0

        // Act: rebuild
        try await journal.rebuildDerivedFacts(
            for: sam, sessionsASlice: 1,
            between: {
                turns += 1
                try await history.write(RandomHistory.writesBetweenSlices)
            })

        // Assert: rebuilt, and summaries as shipped
        #expect(turns > 2)
        #expect(journal.derivedFactsAreCurrent(for: sam))
        #expect(try journal.invariantViolations() == [])
        for person in history.people {
            #expect(
                try await history.summarizedLines(of: person) == history.shippedLines(of: person))
        }

        // Act: end the rest, as the app's next open does
        try journal.endUnfinishedSessions(startedBefore: .distantFuture)

        // Assert: reviews as shipped
        for person in history.people {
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

extension ChartedLines {
    /// The days of `held` and the cold runs `coldRuns`, by line and day.
    init(held: HeldTempoLines, coldRuns: [SongID: [ColdRunPoint]]) {
        self.init()
        for (song, days) in held.songs {
            for day in days {
                self.held[Day(song: song, section: nil, start: day.day)] = day.bpm
            }
        }
        for (song, sections) in held.sections {
            for section in sections {
                for day in section.days {
                    self.held[Day(song: song, section: section.id, start: day.day)] = day.bpm
                }
            }
        }
        for (line, days) in held.fastest {
            for day in days {
                fastest[Day(song: line.song, section: line.sectionID, start: day.day)] = day.bpm
            }
        }
        self.coldRuns = coldRuns
    }
}
