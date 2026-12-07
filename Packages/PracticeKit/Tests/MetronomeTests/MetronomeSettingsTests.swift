import Metronome
import Testing

struct MetronomeSettingsTests {
    @Test func sixEightAccentsTheStartOfEachGroupOfThree() {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.setMeter(beats: 6, noteValue: 8)

        // Assert: beats 1 and 4 accented, the rest ordinary
        #expect(settings.groupStarts == [0, 3])
        #expect(
            (0..<6).map(settings.emphasis(ofBeat:)) == [
                .accent, .normal, .normal, .accent, .normal, .normal,
            ])
    }

    @Test func accentingTheGroupsAfterAllEvenPutsBothAccentsBack() {
        // Arrange
        var settings = MetronomeSettings()
        settings.setMeter(beats: 6, noteValue: 8)
        settings.allEven()

        // Act
        settings.accentGroupStarts()

        // Assert
        #expect(settings.emphasis(ofBeat: 0) == .accent)
        #expect(settings.emphasis(ofBeat: 3) == .accent)
    }

    @Test(arguments: [
        (2, 4, true), (3, 4, false), (4, 4, true), (5, 4, false), (6, 8, false), (7, 8, false),
    ])
    func onlyTwoFourAndFourFourHaveABackbeat(beats: Int, noteValue: Int, hasBackbeat: Bool) {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.setMeter(beats: beats, noteValue: noteValue)

        // Assert
        #expect(settings.hasBackbeat == hasBackbeat)
    }
}
