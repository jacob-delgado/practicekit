import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The review fold's two ways in agree on seeded random runs through:
/// counted on from what was kept, part by part as sessions end, or
/// folded from scratch, newest first. The runs cross the date line
/// eastward as they go, so a later run is often on an earlier day,
/// which neither reads.
@MainActor
struct ReviewFoldTests {
    /// The seeds run.
    nonisolated static let seeds: [UInt64] = Array(0..<64)

    /// The calendars the runs' sessions begin in, in turn: Kiritimati,
    /// fourteen hours ahead of UTC, then Pago Pago, eleven behind.
    private static let calendars: [Calendar] = ["Pacific/Kiritimati", "Pacific/Pago_Pago"].map {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: $0) ?? .gmt
        return calendar
    }

    /// How a miss went, as kept or not: stopped twice as often, so runs
    /// of stops come up.
    private static let misses: [ReviewRun.Ending?] = [
        nil, .stopped, .stopped, .keptGoing, .missed, .clean,
    ]

    /// Some runs through of one song, a minute to two hours apart, oldest
    /// first, of every kind, part and ending, a miss said or not.
    private static func runs(using generator: inout SeededGenerator) -> [RunFacts] {
        let song = SongID()
        let part = SectionID()
        var playedAt = DaySummaryFixture.noon
        return (0..<Int.random(in: 0...12, using: &generator)).map { index in
            playedAt += Double(Int.random(in: 60...7_200, using: &generator))
            return RunFacts(
                song: song, day: DayNumber(playedAt, in: calendars[index % calendars.count]),
                playedAt: playedAt,
                kind: Bool.random(using: &generator) ? .review : .playThrough,
                part: Int.random(in: 0..<4, using: &generator) == 0 ? part : nil,
                isClean: Int.random(in: 0..<3, using: &generator) == 0,
                miss: misses[Int.random(in: misses.indices, using: &generator)])
        }
    }

    /// When the song came into Can play: never, before every run, at one
    /// of them, or between two.
    private static func since(
        of runs: [RunFacts], using generator: inout SeededGenerator
    ) -> Date? {
        switch Int.random(in: 0..<4, using: &generator) {
        case 0: nil
        case 1: DaySummaryFixture.noon
        case 2: runs.randomElement(using: &generator)?.playedAt
        default: runs.randomElement(using: &generator).map { $0.playedAt - 30 }
        }
    }

    @Test(arguments: seeds)
    func countingOnAsSessionsEndEqualsFoldingFromScratch(seed: UInt64) {
        // Arrange: the runs cut into sessions' worth at random
        var generator = SeededGenerator(seed: seed)
        let runs = Self.runs(using: &generator)
        let since = Self.since(of: runs, using: &generator)
        var sessions: [[RunFacts]] = [[]]
        for run in runs {
            if Bool.random(using: &generator) { sessions.append([]) }
            sessions[sessions.count - 1].append(run)
        }

        // Act
        var kept = ReviewFacts.none
        var couldContinue: [Bool] = []
        var continued: [ReviewFacts] = []
        var fromScratch: [ReviewFacts] = []
        var played: [RunFacts] = []
        for session in sessions {
            couldContinue.append(ReviewFold.canContinue(kept, with: session, since: since))
            kept = ReviewFold.continue(kept, with: session, since: since)
            played += session
            continued.append(kept)
            fromScratch.append(ReviewFold.fromScratch(newestFirst: played.reversed(), since: since))
        }

        // Assert
        #expect(couldContinue.allSatisfy { $0 })
        #expect(continued == fromScratch)
    }

    @Test func aRunNoNewerThanTheLastReviewKeptCantBeCountedOn() {
        // Arrange: a stopped review kept, and a run at that moment
        let song = SongID()
        let noon = DaySummaryFixture.noon
        let stopped = RunFacts(
            song: song, day: DaySummaryFixture.day, playedAt: noon, isClean: false, miss: .stopped)
        let kept = ReviewFold.continue(.none, with: [stopped], since: noon)

        // Act
        let canContinue = ReviewFold.canContinue(kept, with: [stopped], since: noon)

        // Assert
        #expect(kept == ReviewFacts(lastWholeReviewAt: noon, stoppedInARow: 1))
        #expect(!canContinue)
    }
}

/// Whether runs read back to a moment settle a song's review facts, so a
/// count from scratch stops reading: at its edges.
struct ReviewFoldSettledTests {
    private static let moment = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day = DayNumber(kept: 20_787)
    private static let song = SongID()

    /// A run through at the moment, `kind` over `part`, clean or ending
    /// `miss`.
    private static func run(
        _ kind: ReviewRun.Kind = .review, part: SectionID? = nil, isClean: Bool = true,
        miss: ReviewRun.Ending? = nil, at playedAt: Date = moment
    ) -> RunFacts {
        RunFacts(
            song: song, day: day, playedAt: playedAt, kind: kind, part: part, isClean: isClean,
            miss: miss)
    }

    /// Runs read back to the moment, when the song came into Can play,
    /// and whether they settle it.
    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let runs: [RunFacts]
        let since: Date?
        let settles: Bool

        var testDescription: String { name }
    }

    @Test(arguments: [
        Case(name: "never in Can play", runs: [], since: nil, settles: true),
        Case(name: "in Can play after it", runs: [], since: moment + 1, settles: true),
        Case(name: "in Can play at it", runs: [], since: moment, settles: false),
        Case(name: "a clean whole review at it", runs: [run()], since: moment, settles: true),
        Case(
            name: "one that kept going at it", runs: [run(isClean: false, miss: .keptGoing)],
            since: moment - 60, settles: true),
        Case(
            name: "one that stopped at it", runs: [run(isClean: false, miss: .stopped)],
            since: moment - 60, settles: false),
        Case(
            name: "a clean part review at it", runs: [run(part: SectionID())],
            since: moment - 60, settles: false),
        Case(
            name: "a clean play-through at it", runs: [run(.playThrough)], since: moment - 60,
            settles: false),
        Case(
            name: "a clean whole review before it", runs: [run(at: moment - 1)],
            since: moment - 60, settles: false),
    ])
    func runsSettleTheFactsOnlyWhenNoEarlierRunCanChangeThem(_ settled: Case) {
        // Act
        let settles = ReviewFold.isSettled(settled.runs, since: settled.since, past: Self.moment)

        // Assert
        #expect(settles == settled.settles)
    }
}
