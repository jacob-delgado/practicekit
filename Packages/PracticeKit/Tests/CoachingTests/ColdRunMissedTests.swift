import Coaching
import Foundation
import Journal
import Testing

/// What a missed cold run that tried the song alone says: the days it
/// starts over, when any had counted, and how to play the reps.
struct ColdRunMissedTests {
    private static let since = Date(timeIntervalSince1970: 1_800_000_000)
    private static let alone = HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent)
    private static let reps = "Play your reps at full speed with the song's guitar still off."

    @Test func aMissAfterADayCountedStartsTheDaysOver() throws {
        // Act
        let missed = try #require(
            ColdRunMissed(
                missedColdRun: Self.alone, at: .atFullSpeed(since: Self.since, coldRunDays: 1),
                needed: 2))

        // Assert
        #expect(missed.said == "That starts the 2 days over: next time can be day 1. " + Self.reps)
    }

    @Test func whatTheMissDidToTheDaysIsSaidAlone() throws {
        // Act
        let missed = try #require(
            ColdRunMissed(
                missedColdRun: Self.alone, at: .atFullSpeed(since: Self.since, coldRunDays: 1),
                needed: 2))

        // Assert: for a step that asks for no reps
        #expect(missed.daysSaid == "That starts the 2 days over: next time can be day 1.")
    }

    @Test func aMissWithNoDayCountedDidNothingToTheDays() throws {
        // Act
        let missed = try #require(
            ColdRunMissed(
                missedColdRun: Self.alone, at: .atFullSpeed(since: Self.since, coldRunDays: 0),
                needed: 2))

        // Assert
        #expect(missed.daysSaid == nil)
    }

    @Test func aMissWithNoDayCountedSaysOnlyHowToPlayTheReps() throws {
        // Act
        let missed = try #require(
            ColdRunMissed(
                missedColdRun: Self.alone, at: .atFullSpeed(since: Self.since, coldRunDays: 0),
                needed: 2))

        // Assert
        #expect(missed.said == Self.reps)
    }

    @Test(arguments: [
        (HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent), FullSpeedStage.ready),
        (HowPlayed(tempoBPM: 110, fullSpeedBPM: 120, guitar: .silent), .belowFullSpeed),
        (
            HowPlayed(tempoBPM: 110, fullSpeedBPM: 120, guitar: .silent),
            .atFullSpeed(since: since, coldRunDays: 1)
        ),
        (
            HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, guitar: .heard),
            .atFullSpeed(since: since, coldRunDays: 1)
        ),
    ])
    func aMissThatDidntTryTheSongAloneOrCouldntCountSaysNothing(
        played: HowPlayed, stage: FullSpeedStage
    ) {
        // Act
        let missed = ColdRunMissed(missedColdRun: played, at: stage, needed: 2)

        // Assert
        #expect(missed == nil)
    }

    @Test func progressSaysWhatAMissDoesInTheSameWords() {
        // Act
        let said = ColdRunMissed.startsOver(needed: 3)

        // Assert
        #expect(said == "starts the 3 days over")
    }
}
