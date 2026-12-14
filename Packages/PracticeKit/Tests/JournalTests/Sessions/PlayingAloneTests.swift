import Journal
import Testing

/// What playing a song alone asks of a run: full speed or past it, the
/// song's guitar off, in the band's key.
struct PlayingAloneTests {
    @Test(arguments: [
        (92, GuitarPart.silent, false, true), (96, .silent, false, true),
        (91, .silent, false, false), (92, .heard, false, false), (92, .silent, true, false),
    ])
    func aRunTriesItAloneOnlyAtFullSpeedWithTheGuitarOffInTheBandsKey(
        bpm: Int, guitar: GuitarPart, offTheBandsKey: Bool, tried: Bool
    ) {
        // Act
        let isTried = PlayingAlone.isTried(
            atBPM: bpm, fullSpeedBPM: 92, guitar: guitar, offTheBandsKey: offTheBandsKey)

        // Assert
        #expect(isTried == tried)
    }
}
