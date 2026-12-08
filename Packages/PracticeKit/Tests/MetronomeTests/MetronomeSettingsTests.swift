import Metronome
import Testing

struct MetronomeSettingsTests {
    /// 6/8 is felt in two, and 12/8, a slow blues's or ballad's, in four.
    @Test(arguments: [(Meter(beats: 6, noteValue: 8), 2), (Meter(beats: 12, noteValue: 8), 4)])
    func aCompoundMeterIsCountedInDottedQuarterBeatsOfThreeEighths(meter: Meter, beats: Int) {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.setMeter(meter)

        // Assert: the first beat accented, each clicking its three eighths
        #expect(settings.beatsPerBar == beats)
        #expect(settings.clicksPerBeat == 3)
        #expect(settings.emphasis(ofBeat: 0) == .accent)
        #expect((1..<beats).map(settings.emphasis(ofBeat:)).allSatisfy { $0 == .normal })
    }

    @Test func twelveEightIsOfferedForSlowBluesAndBallads() {
        // Act & Assert
        #expect(Meter.offered.contains(Meter(beats: 12, noteValue: 8)))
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

    @Test(arguments: [
        (Meter(beats: 4, noteValue: 4), [EmphasisPreset.accentOnOne, .allEven, .backbeat]),
        (Meter(beats: 3, noteValue: 4), [.accentOnOne, .allEven]),
    ])
    func theBackbeatIsOfferedOnlyWhereThereIsOne(meter: Meter, presets: [EmphasisPreset]) {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.setMeter(meter)

        // Assert
        #expect(settings.presets == presets)
    }

    @Test(arguments: EmphasisPreset.allCases)
    func theBeatsSayWhichPresetSetThem(preset: EmphasisPreset) {
        // Arrange: a beat set by hand, so no preset matches yet
        var settings = MetronomeSettings()
        settings.setEmphasis(.silent, ofBeat: 0)

        // Act
        settings.apply(preset)

        // Assert
        #expect(settings.preset == preset)
    }

    @Test func aBeatSetByHandIsNoPreset() {
        // Arrange
        var settings = MetronomeSettings()

        // Act: beat 3 silenced
        settings.setEmphasis(.silent, ofBeat: 2)

        // Assert
        #expect(settings.preset == nil)
    }

    @Test func theBackbeatInTwoFourIsBeatTwo() {
        // Arrange
        var settings = MetronomeSettings()
        settings.setMeter(Meter(beats: 2, noteValue: 4))

        // Act
        settings.apply(.backbeat)

        // Assert
        #expect((0..<2).map(settings.emphasis(ofBeat:)) == [.silent, .normal])
    }
}
