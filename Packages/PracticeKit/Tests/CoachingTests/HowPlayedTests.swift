import Coaching
import Journal
import Practice
import PracticeVocabulary
import Testing
import Theory

/// How a run was played, as the coach says it, and whether it was a day
/// toward playing the song alone.
struct HowPlayedTests {
    /// The whole song at its full speed of 120 BPM, its guitar off, in
    /// the band's key: what a day toward playing it alone asks.
    private static let alone = HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent)

    @Test func aRunWithKeyMovedSaysHowFar() {
        // Arrange
        let played = HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, keyShift: .up(1))

        // Act
        let said = played.said(.clean)

        // Assert
        #expect(said == "clean at full speed (120 BPM), with Key a half step up")
    }

    @Test func aRunOfASongWhoseTempoIsEstimatedSaysAbout() {
        // Arrange
        let played = HowPlayed(
            tempoBPM: 120, fullSpeedBPM: 120, tempoCertainty: .estimated, guitar: .silent)

        // Act
        let said = played.said(.clean)

        // Assert
        #expect(said == "clean at full speed (about 120 BPM), with the song's guitar off")
    }

    @Test(arguments: [
        (92, "once through at full speed (about 92 BPM), the song's guitar off: miss, kept going"),
        (82, "once through at about 82 of 92 BPM, the song's guitar off: miss, kept going"),
    ])
    func aRunThroughOfASongWhoseTempoIsEstimatedSaysAboutAsItsPromptDoes(
        tempoBPM: Int, expected: String
    ) {
        // Arrange
        let played = HowPlayed(
            tempoBPM: tempoBPM, fullSpeedBPM: 92, tempoCertainty: .estimated, guitar: .silent)
        let rating = ReviewRun.Rating(kind: .review, ending: .keptGoing)

        // Act
        let said = played.said(rating)

        // Assert
        #expect(said == expected)
    }

    @Test func aRunThroughOfASongWhoseTempoIsKnownSaysItAsTheJournalDoes() {
        // Arrange
        let played = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent)
        let rating = ReviewRun.Rating(kind: .review, ending: .keptGoing)

        // Act
        let said = played.said(rating)

        // Assert
        #expect(
            said
                == StepTally.RunThrough(rating, tempoBPM: 92, fullSpeedBPM: 92, isGuitarOff: true)
                .line)
        #expect(
            said == "once through at full speed (92 BPM), the song's guitar off: miss, kept going")
    }

    @Test func aRunWithTheGuitarOffSaysSo() {
        // Act
        let said = Self.alone.said(.miss)

        // Assert
        #expect(said == "not clean, at full speed (120 BPM), with the song's guitar off")
    }

    @Test func aRunToTheClickAloneSaysSoAndNotTheSongsSetUp() {
        // Arrange
        var played = Self.alone
        played.backing = .clickAlone

        // Act
        let said = played.said(.clean)

        // Assert
        #expect(said == "clean at full speed (120 BPM), to the click alone")
    }

    @Test func theWholeSongAtFullSpeedWithItsGuitarOffInTheBandsKeyTriesAlone() {
        // Act
        let triesAlone = Self.alone.triesAlone

        // Assert
        #expect(triesAlone)
    }

    @Test(arguments: [
        HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent, keyShift: .up(1)),
        HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, guitar: .heard),
        HowPlayed(tempoBPM: 114, fullSpeedBPM: 120, guitar: .silent),
        HowPlayed(tempoBPM: nil, fullSpeedBPM: nil, guitar: .silent),
        HowPlayed(
            tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent,
            covering: .section(id: "chorus", name: "Chorus", loop: 30...45)),
        HowPlayed(tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent, backing: .clickAlone),
    ])
    func aRunPlayedOtherwiseIsntADayOfPlayingTheSongAlone(_ played: HowPlayed) {
        // Act
        let triesAlone = played.triesAlone

        // Assert
        #expect(!triesAlone)
    }

    @Test func aRunWithKeyMovedToMatchTheSongsTuningTriesAlone() {
        // Arrange: a song in E♭ standard, shifted up a fret for a
        // standard-tuned guitar, which plays the band's shapes
        let played = HowPlayed(
            tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent, keyShift: .up(1), bandsKey: .up(1))

        // Act
        let triesAlone = played.triesAlone

        // Assert
        #expect(triesAlone)
    }

    @Test func aRunInTheBandsKeyForTheGuitarSaysNoKey() {
        // Arrange
        let played = HowPlayed(
            tempoBPM: 120, fullSpeedBPM: 120, guitar: .silent, keyShift: .up(1), bandsKey: .up(1))

        // Act
        let said = played.said(.clean)

        // Assert
        #expect(said == "clean at full speed (120 BPM), with the song's guitar off")
    }

    @Test func aRunInTheBandsKeyForTheGuitarIsKeptAsOneInTheSongsKey() {
        // Arrange
        let played = HowPlayed(keyShift: .up(1), bandsKey: .up(1))

        // Act & Assert
        #expect(played.keyOffTheBands == .none)
    }

    @Test func aRunWithKeyMovedPastTheTuningsShiftIsKeptWithItsKey() {
        // Arrange
        let played = HowPlayed(keyShift: .up(3), bandsKey: .up(1))

        // Act & Assert
        #expect(played.keyOffTheBands == .up(3))
        #expect(!played.isInTheBandsKey)
    }

    @Test func aRunToTheClickAloneCoversNoneOfTheSong() {
        // Arrange
        var played = Self.alone
        played.backing = .clickAlone

        // Act
        let coverage = played.coverage

        // Assert
        #expect(coverage == .clickAlone)
        #expect(Self.alone.coverage == .wholeSong)
    }

    /// A song's run keeps its share of full speed as shown, so it reads
    /// back as it showed: 72 of 92 is 72/92, to the click alone too.
    @Test(arguments: [HowPlayed.Backing.song, .clickAlone])
    func aSongsRunKeepsItsShareOfFullSpeedAsShown(backing: HowPlayed.Backing) {
        // Arrange
        let played = HowPlayed(tempoBPM: 72, fullSpeedBPM: 92, backing: backing)

        // Act
        let tempo = played.repTempo(in: .song, clickBPM: 60)

        // Assert
        #expect(tempo == .song(speed: 72.0 / 92))
    }

    @Test(arguments: [(Int?.some(60), RepTempo.metronome(bpm: 60)), (nil, .unmeasured)])
    func aStepOnNoSongKeepsTheMetronomesBPM(clickBPM: Int?, kept: RepTempo) {
        // Arrange
        let played = HowPlayed(tempoBPM: 72, fullSpeedBPM: 92)

        // Act
        let tempo = played.repTempo(in: .scale, clickBPM: clickBPM)

        // Assert
        #expect(tempo == kept)
    }

    @Test(arguments: [(Int?.none, Int?.some(92)), (72, nil), (72, 0)])
    func aSongsRunWithoutItsTempoOrFullSpeedIsUnmeasured(tempoBPM: Int?, fullSpeedBPM: Int?) {
        // Arrange
        let played = HowPlayed(tempoBPM: tempoBPM, fullSpeedBPM: fullSpeedBPM)

        // Act
        let tempo = played.repTempo(in: .song, clickBPM: 60)

        // Assert
        #expect(tempo == .unmeasured)
    }
}
