import Metronome
import Testing

/// The speed trainer steps up only for clean runs.
struct MetronomeTrainerTests {
    private static func trainerSettings(cleanRuns: Int = 2) -> MetronomeSettings {
        var settings = MetronomeSettings()
        settings.tempoBPM = 100
        settings.trainerStepBPM = 5
        settings.trainerCleanRuns = cleanRuns
        settings.trainerCapBPM = 110
        return settings
    }

    @Test func cleanRunsInARowStepTheTempoUp() {
        // Arrange
        var settings = Self.trainerSettings()
        var trainer = MetronomeTrainer()

        // Act
        trainer.clean(&settings)
        let afterOne = settings.tempoBPM
        trainer.clean(&settings)

        // Assert
        #expect(afterOne == 100)
        #expect(settings.tempoBPM == 105)
        #expect(trainer.cleanInARow == 0)
    }

    @Test func aMissHoldsTheTempoAndStartsTheCountAgain() {
        // Arrange
        var settings = Self.trainerSettings()
        var trainer = MetronomeTrainer()
        trainer.clean(&settings)

        // Act
        trainer.miss()
        trainer.clean(&settings)

        // Assert
        #expect(settings.tempoBPM == 100)
        #expect(trainer.cleanInARow == 1)
    }

    @Test func itStopsAtItsCap() {
        // Arrange
        var settings = Self.trainerSettings(cleanRuns: 1)
        var trainer = MetronomeTrainer()

        // Act
        for _ in 0..<5 { trainer.clean(&settings) }

        // Assert
        #expect(settings.tempoBPM == 110)
    }

    @Test func withTheTrainerOffACleanRunChangesNothing() {
        // Arrange
        var settings = Self.trainerSettings(cleanRuns: 1)
        settings.trainerStepBPM = 0
        var trainer = MetronomeTrainer()

        // Act
        trainer.clean(&settings)

        // Assert
        #expect(settings.tempoBPM == 100)
        #expect(trainer.cleanInARow == 0)
    }

    /// The trainer turned on at 230 BPM asks for a cap of 250, past the
    /// person's fastest.
    @Test func theTrainerNeverStepsPastThePersonsFastest() {
        // Arrange
        var settings = Self.trainerSettings(cleanRuns: 1)
        settings.tempoBPM = 238
        settings.trainerCapBPM = 250
        var trainer = MetronomeTrainer()

        // Act
        trainer.clean(&settings)

        // Assert
        #expect(settings.tempoBPM == 240)
    }
}
