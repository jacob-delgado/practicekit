import Coaching
import Practice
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
}
