import Foundation
import Testing
import Tuner

/// The tuner the app opens on, left: said in tune, or left for another
/// screen after the last string heard was in tune.
struct LaunchTuningTests {
    /// The A string, 110 Hz, `cents` off.
    private static func aString(cents: Double) -> TunerReading {
        TunerReading(hertz: 110 * pow(2, cents / 1_200))
    }

    private static let leftAt = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func sayingTheGuitarIsInTuneRecordsWhen() {
        // Arrange
        var tuning = LaunchTuning()

        // Act
        tuning.sayTuned(at: Self.leftAt)

        // Assert
        #expect(tuning.tunedAt == Self.leftAt)
    }

    @Test func leavingAfterAStringHeardInTuneCountsAsTuned() {
        // Arrange: the A string heard sharp, then brought in tune
        var tuning = LaunchTuning()
        tuning.hear(Self.aString(cents: 8))
        tuning.hear(Self.aString(cents: 1))

        // Act: Today chosen in the sidebar
        tuning.leave(at: Self.leftAt)

        // Assert
        #expect(tuning.tunedAt == Self.leftAt)
    }

    @Test func leavingAfterAStringHeardOutOfTuneDoesnt() {
        // Arrange: in tune, then knocked sharp
        var tuning = LaunchTuning()
        tuning.hear(Self.aString(cents: 1))
        tuning.hear(Self.aString(cents: 8))

        // Act
        tuning.leave(at: Self.leftAt)

        // Assert
        #expect(tuning.tunedAt == nil)
    }

    @Test func leavingWithNothingHeardDoesnt() {
        // Arrange
        var tuning = LaunchTuning()

        // Act
        tuning.leave(at: Self.leftAt)

        // Assert
        #expect(tuning.tunedAt == nil)
    }

    @Test func aStringInTuneIsKeptThroughTheSilenceAfter() {
        // Arrange: in tune, then the string let ring out
        var tuning = LaunchTuning()
        tuning.hear(Self.aString(cents: 1))
        tuning.hear(nil)

        // Act
        tuning.leave(at: Self.leftAt)

        // Assert
        #expect(tuning.tunedAt == Self.leftAt)
    }

    @Test func leavingKeepsTheTimeTheGuitarWasSaidInTune() {
        // Arrange: said in tune, then out of tune and left
        var tuning = LaunchTuning()
        tuning.sayTuned(at: Self.leftAt)
        tuning.hear(Self.aString(cents: 8))

        // Act
        tuning.leave(at: Self.leftAt.addingTimeInterval(60))

        // Assert
        #expect(tuning.tunedAt == Self.leftAt)
    }
}
