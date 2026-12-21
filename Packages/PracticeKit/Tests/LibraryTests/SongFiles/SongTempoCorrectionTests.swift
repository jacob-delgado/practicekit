import Library
import PracticeVocabulary
import Testing

@Suite struct SongTempoCorrectionTests {
    @Test(arguments: [
        (TempoCorrection.halve, 184.0, 92.0), (.double, 46, 92), (.third, 276, 92),
        (.triple, 30, 90), (.tapped(bpm: 96), 184, 96),
    ])
    func aCorrectedTempoIsConfirmed(correction: TempoCorrection, found: Double, corrected: Double) {
        // Arrange
        let tempo = SongTempo(foundBPM: found)

        // Act
        let fixed = tempo.correcting(correction)

        // Assert: the tempo moves and is confirmed, the one found kept
        #expect(fixed == SongTempo(foundBPM: found, confirmedBPM: corrected))
    }

    @Test func goingBackToTheFoundTempoGivesItExactly() throws {
        // Arrange: found at 93, halved to 47 (46.5 rounded)
        let halved = try #require(SongTempo(foundBPM: 93).correcting(.halve))

        // Act
        let back = halved.correcting(.asFound)

        // Assert: 93, not 47 doubled to 94
        #expect(halved.bpm == 47)
        #expect(back?.bpm == 93)
    }

    @Test func aCorrectionIsWorkedOutFromTheTempoFoundAsAWholeBPM() throws {
        // Arrange
        let halved = try #require(SongTempo(foundBPM: 93.2).correcting(.halve))

        // Act
        let correctable = halved.correctable

        // Assert
        #expect(halved.foundBPM == 93.2)
        #expect(correctable == CorrectableTempo(fullSpeed: 47, found: 93))
    }

    @Test(arguments: [(TempoCorrection.halve, 46.0), (.double, 184)])
    func aCorrectionIsOfTheWholeTempoFoundAndSavesAWholeTempo(
        correction: TempoCorrection, corrected: Double
    ) {
        // Arrange: found at 91.6, shown as 92
        let tempo = SongTempo(foundBPM: 91.6)

        // Act
        let fixed = tempo.correcting(correction)

        // Assert: of 92, never 45.8 or 183.2
        #expect(fixed?.confirmedBPM == corrected)
    }

    @Test func aTempoWithNothingFoundCanOnlyBeTapped() {
        // Arrange
        let tempo = SongTempo()

        // Act
        let halved = tempo.correcting(.halve)
        let tapped = tempo.correcting(.tapped(bpm: 96))

        // Assert
        #expect(halved == nil)
        #expect(tapped?.bpm == 96)
    }

    @Test func aTempoThatLooksRightIsConfirmedAsItIs() {
        // Arrange
        let tempo = SongTempo(foundBPM: 92)

        // Act
        let confirmed = tempo.confirming()

        // Assert
        #expect(confirmed == SongTempo(foundBPM: 92, confirmedBPM: 92))
        #expect(confirmed.isConfirmed)
    }
}
