import Library
import Testing

struct TempoCorrectionTests {
    @Test(arguments: [
        (heard: 90.0, speed: 0.75, tempo: 120),
        (heard: 120, speed: 1, tempo: 120),
        (heard: 61, speed: 0.5, tempo: 122),
        (heard: 100, speed: 0.7, tempo: 143),
        (heard: 70.5, speed: 0.75, tempo: 94),
    ])
    func aTempoTappedAlongASlowedSongIsItsTempoAtFullSpeed(
        heard: Double, speed: Double, tempo: Int
    ) {
        // Act
        let correction = TempoCorrection.tapped(heard, atSpeed: speed)

        // Assert
        #expect(correction == .tapped(bpm: tempo))
    }

    @Test(arguments: [
        (heard: 1_714.0, speed: 1.0),
        (heard: 25, speed: 1),
        (heard: 200, speed: 0.5),
        (heard: 250, speed: 1),
        (heard: 36, speed: 1),
        (heard: 30, speed: 0.8),
    ])
    func aTappedTempoNoSongHasIsRefused(heard: Double, speed: Double) {
        // Act
        let correction = TempoCorrection.tapped(heard, atSpeed: speed)

        // Assert
        #expect(correction == nil)
    }

    @Test(arguments: [
        (found: 92, offered: [TempoCorrection.halve, .double]),
        (found: 160, offered: [.halve, .third]),
        (found: 60, offered: [.double, .triple]),
        (found: 240, offered: [.halve, .third]),
    ])
    func onlyCorrectionsToATempoASongCanHaveAreOffered(
        found: Int, offered: [TempoCorrection]
    ) {
        // Act
        let corrections = CorrectableTempo(fullSpeed: found).offered

        // Assert
        #expect(corrections == offered)
    }

    @Test(arguments: [
        (fullSpeed: 47, found: 93, offered: [TempoCorrection.asFound, .double]),
        (fullSpeed: 120, found: 92, offered: [.asFound, .halve, .double]),
    ])
    func aCorrectedTempoOffersTheFoundOneAndItsShares(
        fullSpeed: Int, found: Int, offered: [TempoCorrection]
    ) {
        // Act
        let corrections = CorrectableTempo(fullSpeed: fullSpeed, found: found).offered

        // Assert: never the tempo there is again (93's half is 47)
        #expect(corrections == offered)
    }

    @Test(arguments: [
        (correction: TempoCorrection.double, tempo: 186), (.asFound, 93), (.third, 31),
    ])
    func aCorrectionIsOfTheTempoFoundRoundedOnce(correction: TempoCorrection, tempo: Int) {
        // Arrange: found at 93, halved to 47
        let song = CorrectableTempo(fullSpeed: 47, found: 93)

        // Act
        let corrected = song.tempo(of: correction)

        // Assert: of 93, never 47's 94
        #expect(corrected == tempo)
    }

    @Test(arguments: [
        (correction: TempoCorrection.halve, fullSpeed: 91, tempo: 46),
        (correction: .third, fullSpeed: 160, tempo: 53),
        (correction: .double, fullSpeed: 92, tempo: 184),
        (correction: .tapped(bpm: 96), fullSpeed: 92, tempo: 96),
        (correction: .typed(bpm: 88), fullSpeed: 92, tempo: 88),
        (correction: .asFound, fullSpeed: 92, tempo: 92),
    ])
    func aCorrectionGivesAWholeTempo(correction: TempoCorrection, fullSpeed: Int, tempo: Int) {
        // Act
        let corrected = correction.corrected(fullSpeed)

        // Assert
        #expect(corrected == tempo)
    }

    @Test(arguments: [
        (typed: 46, fullSpeed: 92, correction: TempoCorrection.halve),
        (typed: 184, fullSpeed: 92, correction: .double),
        (typed: 40, fullSpeed: 120, correction: .third),
        (typed: 180, fullSpeed: 60, correction: .triple),
        (typed: 47, fullSpeed: 92, correction: .typed(bpm: 47)),
        (typed: 30, fullSpeed: 92, correction: .typed(bpm: 40)),
        (typed: 300, fullSpeed: 92, correction: .typed(bpm: 240)),
    ])
    func aTypedTempoIsTheCorrectionThatGivesItOrATempoOfItsOwn(
        typed: Int, fullSpeed: Int, correction: TempoCorrection
    ) {
        // Act
        let chosen = CorrectableTempo(fullSpeed: fullSpeed).choice(typing: typed)

        // Assert
        #expect(chosen == correction)
    }

    @Test(arguments: [
        (typed: 93, correction: TempoCorrection.asFound), (typed: 186, correction: .double),
        (typed: 94, correction: .typed(bpm: 94)),
    ])
    func typingWhatTheFoundTempoGivesChoosesIt(typed: Int, correction: TempoCorrection) {
        // Arrange: found at 93, halved to 47
        let song = CorrectableTempo(fullSpeed: 47, found: 93)

        // Act
        let chosen = song.choice(typing: typed)

        // Assert
        #expect(chosen == correction)
    }

    @Test func withNoTempoFoundATypedTempoIsATempoOfItsOwn() {
        // Act
        let chosen = CorrectableTempo(fullSpeed: nil).choice(typing: 100)

        // Assert
        #expect(chosen == .typed(bpm: 100))
    }

    @Test func typingTheTempoThereIsKeepsIt() {
        // Act
        let chosen = CorrectableTempo(fullSpeed: 47, found: 93).choice(typing: 47)

        // Assert
        #expect(chosen == nil)
    }

    @Test func withNoTempoFoundOnlyTappingIsOffered() {
        // Act
        let corrections = CorrectableTempo(fullSpeed: nil).offered

        // Assert
        #expect(corrections.isEmpty)
    }
}

struct TapReadingTests {
    @Test(arguments: [
        (heard: 90.0, speed: 1.0, fullSpeed: 92, reading: TapReading.matchesTempo),
        (heard: 70, speed: 0.75, fullSpeed: 92, reading: .matchesTempo),
        (heard: 47, speed: 1, fullSpeed: 92, reading: .matches(.halve)),
        (heard: 135, speed: 0.75, fullSpeed: 92, reading: .matches(.double)),
        (heard: 175, speed: 1, fullSpeed: 60, reading: .matches(.triple)),
        (heard: 52, speed: 1, fullSpeed: 160, reading: .matches(.third)),
        (heard: 99, speed: 1, fullSpeed: 92, reading: .near(nil, bpm: 99)),
        (heard: 74, speed: 0.75, fullSpeed: 92, reading: .near(nil, bpm: 99)),
        (heard: 104, speed: 1, fullSpeed: 92, reading: .near(nil, bpm: 104)),
        (heard: 52, speed: 1, fullSpeed: 92, reading: .near(.halve, bpm: 52)),
        (heard: 120, speed: 1, fullSpeed: 92, reading: .differs(bpm: 120)),
        (heard: 72, speed: 0.75, fullSpeed: 120, reading: .differs(bpm: 96)),
    ])
    func aTapIsReadAgainstTheTempoAndTheCorrectionsListed(
        heard: Double, speed: Double, fullSpeed: Int, reading: TapReading
    ) {
        // Act: matching within 4%, near within 15%
        let read = CorrectableTempo(fullSpeed: fullSpeed).reading(tapped: heard, atSpeed: speed)

        // Assert
        #expect(read == reading)
    }

    @Test(arguments: [
        (heard: 250.0, speed: 1.0, reading: TapReading.tooFast),
        (heard: 200, speed: 0.75, reading: .tooFast),
        (heard: 36, speed: 1, reading: .tooSlow),
        (heard: 31, speed: 1, reading: .tooSlow),
    ])
    func aTapNoSongsBeatHasIsTooFastOrTooSlow(heard: Double, speed: Double, reading: TapReading) {
        // Act: 92's third, 31, isn't offered: it is too slow for a beat
        let read = CorrectableTempo(fullSpeed: 92).reading(tapped: heard, atSpeed: speed)

        // Assert
        #expect(read == reading)
    }

    @Test func withNoTempoFoundATapIsATempoOfItsOwn() {
        // Act
        let read = CorrectableTempo(fullSpeed: nil).reading(tapped: 96, atSpeed: 1)

        // Assert
        #expect(read == .differs(bpm: 96))
    }

    @Test func aTapMatchingTheFoundTempoOfACorrectedSongMatchesIt() {
        // Arrange: found at 93, halved to 47
        let song = CorrectableTempo(fullSpeed: 47, found: 93)

        // Act
        let read = song.reading(tapped: 92, atSpeed: 1)

        // Assert
        #expect(read == .matches(.asFound))
    }
}
