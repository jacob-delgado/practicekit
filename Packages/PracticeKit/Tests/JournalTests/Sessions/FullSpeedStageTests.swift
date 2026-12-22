import Foundation
import Journal
import Testing

/// The method's last steps: 5 clean in a row at full speed, then a clean
/// cold run of the whole song at full speed with the guitar off, on two
/// different days after that, with no missed one since.
struct FullSpeedStageTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)

    private static func day(_ number: Int) -> Date { monday + Double(number) * 86_400 }

    /// A clean cold run on day `number` at `bpm`, with the guitar `guitar`.
    private static func cold(
        _ number: Int, _ bpm: Int, clean: Bool = true, guitar: GuitarPart = .silent
    ) -> ColdRunPoint {
        ColdRunPoint(day: day(number), bpm: bpm, isClean: clean, guitar: guitar)
    }

    /// A cold run on day `number` at full speed with the guitar off, and
    /// Key moved.
    private static func shifted(_ number: Int, clean: Bool = true) -> ColdRunPoint {
        ColdRunPoint(day: day(number), bpm: 92, isClean: clean, guitar: .silent, keyShifted: true)
    }

    private static func stage(
        held: [DayTempo], coldRuns: [ColdRunPoint]
    ) -> FullSpeedStage {
        FullSpeedStage(held: held, coldRuns: coldRuns, fullSpeedBPM: 92, coldRunDaysNeeded: 2)
    }

    @Test func belowFullSpeedNothingElseCounts() {
        // Arrange: held at 88, cold runs at 92 with the guitar off
        let held = [DayTempo(day: Self.day(0), bpm: 88)]

        // Act
        let stage = Self.stage(held: held, coldRuns: [Self.cold(1, 92), Self.cold(2, 92)])

        // Assert
        #expect(stage == .belowFullSpeed)
    }

    @Test func aColdRunOnTheDayFullSpeedWasFirstHeldCameBeforeIt() {
        // Arrange: full speed first held on day 1; that day's cold run
        let held = [DayTempo(day: Self.day(1), bpm: 92)]

        // Act
        let stage = Self.stage(held: held, coldRuns: [Self.cold(0, 92), Self.cold(1, 92)])

        // Assert: neither counts
        #expect(stage == .atFullSpeed(since: Self.day(1), coldRunDays: 0))
    }

    @Test func onlyCleanFullSpeedColdRunsWithTheGuitarOffCount() {
        // Arrange: after full speed on day 0, cold runs missed, too slow,
        // with the guitar heard, and one that counts
        let held = [DayTempo(day: Self.day(0), bpm: 92)]
        let coldRuns = [
            Self.cold(1, 92, clean: false), Self.cold(2, 88), Self.cold(3, 92, guitar: .heard),
            Self.cold(4, 96),
        ]

        // Act
        let stage = Self.stage(held: held, coldRuns: coldRuns)

        // Assert
        #expect(stage == .atFullSpeed(since: Self.day(0), coldRunDays: 1))
    }

    @Test func aCleanColdRunInAnotherKeyDoesntCount() {
        // Arrange: clean on days 1 and 2, with Key moved
        let held = [DayTempo(day: Self.day(0), bpm: 92)]
        let coldRuns = [Self.shifted(1), Self.shifted(2)]

        // Act
        let stage = Self.stage(held: held, coldRuns: coldRuns)

        // Assert: the song in the band's key is what the person can play
        #expect(stage == .atFullSpeed(since: Self.day(0), coldRunDays: 0))
    }

    @Test func aMissedColdRunInAnotherKeyDoesntStartTheCountAgain() {
        // Arrange: clean on day 1; missed on day 2, with Key moved
        let held = [DayTempo(day: Self.day(0), bpm: 92)]
        let coldRuns = [Self.cold(1, 92), Self.shifted(2, clean: false)]

        // Act
        let stage = Self.stage(held: held, coldRuns: coldRuns)

        // Assert
        #expect(stage == .atFullSpeed(since: Self.day(0), coldRunDays: 1))
    }

    @Test func aMissedColdRunAtFullSpeedStartsTheCountAgain() {
        // Arrange: clean, missed twice, then clean, all at full speed with
        // the guitar off
        let held = [DayTempo(day: Self.day(0), bpm: 92)]
        let coldRuns = [
            Self.cold(1, 92), Self.cold(2, 92, clean: false), Self.cold(3, 92, clean: false),
            Self.cold(4, 92),
        ]

        // Act
        let stage = Self.stage(held: held, coldRuns: coldRuns)

        // Assert: only the clean one since the misses counts
        #expect(stage == .atFullSpeed(since: Self.day(0), coldRunDays: 1))
    }

    @Test func theLatestColdRunAtFullSpeedMustBeClean() {
        // Arrange: two clean days, then a miss
        let held = [DayTempo(day: Self.day(0), bpm: 92)]
        let coldRuns = [Self.cold(1, 92), Self.cold(2, 92), Self.cold(3, 92, clean: false)]

        // Act
        let stage = Self.stage(held: held, coldRuns: coldRuns)

        // Assert
        #expect(stage == .atFullSpeed(since: Self.day(0), coldRunDays: 0))
    }

    @Test func aSlowerOrAccompaniedColdRunNeitherCountsNorStartsItAgain() {
        // Arrange: clean days around a missed run with the guitar heard and
        // a slower one, missed
        let held = [DayTempo(day: Self.day(0), bpm: 92)]
        let coldRuns = [
            Self.cold(1, 92), Self.cold(2, 92, clean: false, guitar: .heard),
            Self.cold(3, 80, clean: false), Self.cold(4, 92),
        ]

        // Act
        let stage = Self.stage(held: held, coldRuns: coldRuns)

        // Assert
        #expect(stage == .ready)
    }

    @Test func theDaysCountFromTheFirstDayFullSpeedWasHeld() {
        // Arrange: full speed held on days 0 and 3, cold runs between
        let held = [DayTempo(day: Self.day(0), bpm: 92), DayTempo(day: Self.day(3), bpm: 94)]

        // Act
        let stage = Self.stage(held: held, coldRuns: [Self.cold(1, 92), Self.cold(2, 92)])

        // Assert
        #expect(stage == .ready)
    }

    @Test func twoDaysOfThemMakeTheSongReady() {
        // Arrange
        let held = [DayTempo(day: Self.day(0), bpm: 92)]

        // Act
        let stage = Self.stage(held: held, coldRuns: [Self.cold(2, 92), Self.cold(5, 92)])

        // Assert
        #expect(stage == .ready)
    }
}
