import Metronome
import Testing

struct MetronomeSettingsTests {
    /// The metronome's audio thread copies its settings every block.
    @Test func settingsHoldNothingOnTheHeap() {
        // Arrange: the settings the audio thread keeps from block to block
        let settings = MetronomeSettings.self

        // Act
        let plain = _isPOD(settings)

        // Assert: copying or dropping them never allocates or frees memory
        #expect(plain)
    }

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

    @Test(arguments: [
        (Meter(beats: 7, noteValue: 8), ["2+2+3", "3+2+2", "2+3+2"]),
        (Meter(beats: 5, noteValue: 4), ["3+2", "2+3"]),
        (Meter(beats: 4, noteValue: 4), []),
        (Meter(beats: 6, noteValue: 8), []),
    ])
    func oddMetersAreGroupedAsMusiciansCountThem(meter: Meter, names: [String]) {
        // Act
        let groupings = meter.groupings

        // Assert
        #expect(groupings.map(\.name) == names)
    }

    @Test func aGroupingIsOfferedAfterTheEvenPresets() {
        // Arrange
        var settings = MetronomeSettings()
        let meter = Meter(beats: 5, noteValue: 4)

        // Act
        settings.setMeter(meter)

        // Assert
        #expect(
            settings.presets == [.accentOnOne, .allEven]
                + meter.groupings.map(EmphasisPreset.grouped))
    }

    @Test(arguments: [
        (Meter(beats: 7, noteValue: 8), "2+2+3", [2, 4]),
        (Meter(beats: 7, noteValue: 8), "3+2+2", [3, 5]),
        (Meter(beats: 7, noteValue: 8), "2+3+2", [2, 5]),
        (Meter(beats: 5, noteValue: 4), "3+2", [3]),
        (Meter(beats: 5, noteValue: 4), "2+3", [2]),
    ])
    func aGroupingAccentsEachGroupAndTheBarsFirstBeatMost(
        meter: Meter, name: String, accented: [Int]
    ) throws {
        // Arrange
        var settings = MetronomeSettings()
        settings.setMeter(meter)
        let grouping = try #require(meter.groupings.first { $0.name == name })

        // Act
        settings.apply(.grouped(grouping))

        // Assert: beat 1 above the other groups' first beats, the rest
        // normal beats, none silent
        let emphases = (0..<meter.beats).map(settings.emphasis(ofBeat:))
        #expect(emphases.first == .strongAccent)
        #expect(emphases.indices.filter { emphases[$0] == .accent } == accented)
        #expect(!emphases.contains(.silent))
        #expect(settings.preset == .grouped(grouping))
    }

    @Test func clickingALightStepsItQuieterThenBackToTheStrongAccent() {
        // Arrange: beat 2 a strong accent
        var settings = MetronomeSettings()
        settings.setEmphasis(.strongAccent, ofBeat: 1)

        // Act: four clicks
        let levels = (0..<4).map { _ in
            settings.cycleEmphasis(ofBeat: 1)
            return settings.emphasis(ofBeat: 1)
        }

        // Assert: every level once, the other beats as they were
        #expect(levels == [.accent, .normal, .silent, .strongAccent])
        #expect(settings.emphasis(ofBeat: 0) == .accent)
        #expect(settings.emphasis(ofBeat: 2) == .normal)
    }

    @Test func onlyAGroupingsPresetHasAGrouping() throws {
        // Arrange
        let grouping = try #require(Meter(beats: 5, noteValue: 4).groupings.first)

        // Act
        let presets: [EmphasisPreset] = [.accentOnOne, .allEven, .backbeat, .grouped(grouping)]

        // Assert
        #expect(presets.map(\.grouping) == [nil, nil, nil, grouping])
    }

    @Test(arguments: [
        ("2+2+3", [0..<2, 2..<4, 4..<7]), ("3+2+2", [0..<3, 3..<5, 5..<7]),
        ("2+3+2", [0..<2, 2..<5, 5..<7]),
    ])
    func aGroupingsBeatsAreGroupedAsItIsWritten(name: String, groups: [Range<Int>]) throws {
        // Arrange
        var settings = MetronomeSettings()
        let meter = Meter(beats: 7, noteValue: 8)
        settings.setMeter(meter)

        // Act
        settings.apply(.grouped(try #require(meter.groupings.first { $0.name == name })))

        // Assert
        #expect(settings.beatGroups == groups)
    }

    @Test(arguments: [EmphasisPreset.accentOnOne, .allEven, .backbeat])
    func aBarWithNoAccentAfterOneIsOneGroup(preset: EmphasisPreset) {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.apply(preset)

        // Assert
        #expect(settings.beatGroups == [0..<4])
    }

    @Test func aBeatAccentedByHandStartsAGroup() {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.setEmphasis(.accent, ofBeat: 2)

        // Assert
        #expect(settings.beatGroups == [0..<2, 2..<4])
    }

    @Test(arguments: [EmphasisPreset.accentOnOne, .allEven, .backbeat])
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

    @Test(arguments: [(0, 1), (1, 1), (2, 2)])
    func aLeadInIsTheCountInChosenAndAtLeastABar(chosen: Int, bars: Int) {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.countInBars = chosen

        // Assert
        #expect(settings.leadInBars == bars)
        #expect(settings.leadInAlone.countInBars == bars)
        #expect(settings.leadingIn.countInBars == bars)
    }

    @Test(arguments: [(Meter(beats: 4, noteValue: 4), 2.0), (Meter(beats: 6, noteValue: 8), 1.0)])
    func aLeadInLastsItsBarsCountedBeatsAtTheTempo(meter: Meter, seconds: Double) {
        // Arrange: 120 BPM, a half second a counted beat
        var settings = MetronomeSettings()
        settings.tempoBPM = 120

        // Act
        settings.setMeter(meter)

        // Assert
        #expect(settings.leadInSeconds == seconds)
    }

    /// 4/4 at 120 BPM, a half second a beat, with two bars of count-in:
    /// four seconds counted up 1 2 3 4 1 2 3 4, as the click counts.
    @Test(arguments: [
        (5.0, 1), (4.0, 1), (3.6, 1), (3.5, 2), (2.1, 4), (2.0, 1), (1.5, 2), (0.2, 4), (0.0, 4),
    ])
    func aLeadInsBeatCountsUpInItsBar(secondsLeft: Double, beat: Int) {
        // Arrange
        var settings = MetronomeSettings()
        settings.tempoBPM = 120
        settings.countInBars = 2

        // Act
        let counted = settings.leadInBeat(secondsLeft: secondsLeft)

        // Assert
        #expect(counted == beat)
    }

    /// − and + keep the person's tempo within 30–240; a song's or a
    /// step's outside it moves into it, never the other way.
    @Test(arguments: [
        (100.0, 5.0, 105.0), (238, 5, 240), (240, 5, 240), (32, -5, 30), (300, -5, 240),
        (300, 5, 300), (23, -5, 23), (23, 5, 30), (480, -1, 240),
    ])
    func aNudgeKeepsThePersonsTempoWithinTheirs(from bpm: Double, by step: Double, to kept: Double)
    {
        // Arrange
        var settings = MetronomeSettings()
        settings.tempoBPM = bpm

        // Act
        settings.nudgeTempo(by: step)

        // Assert
        #expect(settings.tempoBPM == kept)
    }

    /// − and +'s help says the step they take, or, where that isn't
    /// the step, where they go: a song's 23 BPM goes to 30, a step's 250
    /// to 240, and 32 to 30.
    @Test(arguments: [
        (100.0, 5.0, "Click 5 BPM faster"), (100, -5, "Click 5 BPM slower"),
        (100, 1, "Click 1 BPM faster"), (23, 5, "Click faster, to 30 BPM"),
        (250, -5, "Click slower, to 240 BPM"), (32, -5, "Click slower, to 30 BPM"),
        (23, 1, "Click faster, to 30 BPM"),
    ])
    func aNudgesHelpSaysWhereItGoes(from bpm: Double, by step: Double, help: String) {
        // Arrange
        var settings = MetronomeSettings()
        settings.tempoBPM = bpm

        // Act
        let said = settings.nudgeHelp(by: step)

        // Assert
        #expect(said == help)
    }

    /// Two taps a tenth of a second apart are 600 BPM; a slider or a tap
    /// never sets more than 240 or less than 30.
    @Test(arguments: [(600.0, 240.0), (12, 30), (119.6, 120)])
    func aTappedTempoIsKeptWithinThePersons(tapped: Double, kept: Double) {
        // Arrange
        var settings = MetronomeSettings()

        // Act
        settings.chooseTempo(tapped)

        // Assert
        #expect(settings.tempoBPM == kept)
    }
}
