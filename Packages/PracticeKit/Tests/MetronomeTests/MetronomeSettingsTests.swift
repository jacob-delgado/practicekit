import Metronome
import Testing

struct MetronomeSettingsTests {
    @Test func sixEightIsCountedInTwoDottedQuarterBeatsOfThreeEighths() {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.setMeter(Meter(beats: 6, noteValue: 8))

        // Assert: two beats, the first accented, each clicking its three eighths
        #expect(settings.beatsPerBar == 2)
        #expect(settings.clicksPerBeat == 3)
        #expect((0..<2).map(settings.emphasis(ofBeat:)) == [.accent, .normal])
    }

    @Test(arguments: [(Meter(beats: 7, noteValue: 8), 7), (Meter(beats: 5, noteValue: 4), 5)])
    func otherMetersCountEveryNoteOfTheSignature(meter: Meter, beats: Int) {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.setMeter(meter)

        // Assert
        #expect(settings.beatsPerBar == beats)
        #expect(settings.clicksPerBeat == 1)
    }

    @Test func leavingSixEightClicksTheBeatAlone() {
        // Arrange
        var settings = MetronomeSettings()
        settings.setMeter(Meter(beats: 6, noteValue: 8))

        // Act
        settings.setMeter(Meter(beats: 4, noteValue: 4))

        // Assert
        #expect(settings.clicksPerBeat == 1)
    }

    @Test func anotherSimpleMeterKeepsTheClicksChosen() {
        // Arrange
        var settings = MetronomeSettings()
        settings.clicksPerBeat = 2

        // Act
        settings.setMeter(Meter(beats: 3, noteValue: 4))

        // Assert
        #expect(settings.clicksPerBeat == 2)
    }

    @Test(arguments: [
        (2, 4, true), (3, 4, false), (4, 4, true), (5, 4, false), (6, 8, false), (7, 8, false),
    ])
    func onlyTwoFourAndFourFourHaveABackbeat(beats: Int, noteValue: Int, hasBackbeat: Bool) {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.setMeter(Meter(beats: beats, noteValue: noteValue))

        // Assert
        #expect(settings.hasBackbeat == hasBackbeat)
    }
}
