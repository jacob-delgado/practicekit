import AudioEngine
import Testing

struct SpeedTrainerTests {
    @Test func startsAtTheStartingSpeed() throws {
        // Act
        let trainer = try SpeedTrainer(start: 0.6, target: 1.0, step: 0.1)

        // Assert
        #expect(trainer.speed == 0.6)
        #expect(trainer.state == .training(passesAtThisSpeed: 0))
    }

    @Test func eachCompletedPassRaisesTheSpeedOneStep() throws {
        // Arrange
        var trainer = try SpeedTrainer(start: 0.6, target: 1.0, step: 0.1)

        // Act: loop passes
        trainer.passCompleted()
        trainer.passCompleted()

        // Assert
        #expect(abs(trainer.speed - 0.8) < 1e-9)
        #expect(trainer.state == .training(passesAtThisSpeed: 0))
    }

    @Test func itStopsAtTheTargetWithoutOvershooting() throws {
        // Arrange
        var trainer = try SpeedTrainer(start: 0.7, target: 0.95, step: 0.1)

        // Act
        for _ in 0..<5 { trainer.passCompleted() }

        // Assert
        #expect(trainer.speed == 0.95)
        #expect(trainer.state == .reachedTarget)
    }

    @Test func passesCanBeRequiredBeforeEachStep() throws {
        // Arrange: two clean passes at each speed
        var trainer = try SpeedTrainer(start: 0.5, target: 1.0, step: 0.25, passesPerStep: 2)

        // Act: one pass
        trainer.passCompleted()

        // Assert: not yet
        #expect(trainer.speed == 0.5)

        // Act: a second pass
        trainer.passCompleted()

        // Assert: one step up
        #expect(trainer.speed == 0.75)
    }

    @Test(arguments: [
        (1.0, 0.5, 0.1),
        (0.5, 1.0, 0),
        (0.1, 1.0, 0.1),
        (0.5, 3.0, 0.1),
    ])
    func impossibleSettingsAreRefused(start: Double, target: Double, step: Double) {
        // Act & Assert
        #expect(throws: SpeedTrainer.Failure.self) {
            try SpeedTrainer(start: start, target: target, step: step)
        }
    }
}
