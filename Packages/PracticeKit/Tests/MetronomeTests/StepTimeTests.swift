import Metronome
import Testing

struct StepTimeTests {
    /// 6/8, clicking its three eighths a beat.
    private static func sixEight() -> MetronomeSettings {
        var settings = MetronomeSettings()
        settings.setMeter(Meter(beats: 6, noteValue: 8))
        return settings
    }

    @Test func aStepClicksOnceABeatEvenInSixEight() {
        // Arrange
        var settings = Self.sixEight()
        var stepTime = StepTime()

        // Act: a scale step at 80 BPM, one note a click
        stepTime.follow(80, in: &settings)

        // Assert
        #expect(settings.tempoBPM == 80)
        #expect(settings.clicksPerBeat == 1)
    }

    @Test func theStepsEndingGiveBackTheClicksABeatChosen() {
        // Arrange: two steps with a tempo
        var settings = Self.sixEight()
        var stepTime = StepTime()
        stepTime.follow(80, in: &settings)
        stepTime.follow(72, in: &settings)

        // Act: a step without one
        stepTime.follow(nil, in: &settings)

        // Assert: the eighths again, at the last step's tempo
        #expect(settings.clicksPerBeat == 3)
        #expect(settings.tempoBPM == 72)
    }

    @Test func clicksABeatChosenDuringTheStepsAreKept() {
        // Arrange: two clicks a beat chosen while a step played
        var settings = Self.sixEight()
        var stepTime = StepTime()
        stepTime.follow(80, in: &settings)
        settings.clicksPerBeat = 2

        // Act
        stepTime.follow(nil, in: &settings)

        // Assert
        #expect(settings.clicksPerBeat == 2)
    }
}
