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
        let corrections = TempoCorrection.offered(for: found)

        // Assert
        #expect(corrections == offered)
    }

    @Test(arguments: [
        (correction: TempoCorrection.halve, fullSpeed: 91, tempo: 46),
        (correction: .third, fullSpeed: 160, tempo: 53),
        (correction: .double, fullSpeed: 92, tempo: 184),
        (correction: .tapped(bpm: 96), fullSpeed: 92, tempo: 96),
    ])
    func aCorrectionGivesAWholeTempo(correction: TempoCorrection, fullSpeed: Int, tempo: Int) {
        // Act
        let corrected = correction.corrected(fullSpeed)

        // Assert
        #expect(corrected == tempo)
    }

    @Test func withNoTempoFoundOnlyTappingIsOffered() {
        // Act
        let corrections = TempoCorrection.offered(for: nil)

        // Assert
        #expect(corrections.isEmpty)
    }
}

struct TapReadingTests {
    @Test(arguments: [
        (heard: 90.0, speed: 1.0, fullSpeed: 92, reading: TapReading.matchesTempo),
        (heard: 74, speed: 0.75, fullSpeed: 92, reading: .matchesTempo),
        (heard: 99, speed: 1, fullSpeed: 92, reading: .matchesTempo),
        (heard: 47, speed: 1, fullSpeed: 92, reading: .matches(.halve)),
        (heard: 135, speed: 0.75, fullSpeed: 92, reading: .matches(.double)),
        (heard: 175, speed: 1, fullSpeed: 60, reading: .matches(.triple)),
        (heard: 52, speed: 1, fullSpeed: 160, reading: .matches(.third)),
        (heard: 100, speed: 1, fullSpeed: 92, reading: .differs(bpm: 100)),
        (heard: 120, speed: 1, fullSpeed: 92, reading: .differs(bpm: 120)),
        (heard: 72, speed: 0.75, fullSpeed: 120, reading: .differs(bpm: 96)),
    ])
    func aTapIsReadAgainstTheTempoAndTheCorrectionsListed(
        heard: Double, speed: Double, fullSpeed: Int, reading: TapReading
    ) {
        // Act
        let read = TempoCorrection.reading(tapped: heard, atSpeed: speed, fullSpeed: fullSpeed)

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
        let read = TempoCorrection.reading(tapped: heard, atSpeed: speed, fullSpeed: 92)

        // Assert
        #expect(read == reading)
    }

    @Test func withNoTempoFoundATapIsATempoOfItsOwn() {
        // Act
        let read = TempoCorrection.reading(tapped: 96, atSpeed: 1, fullSpeed: nil)

        // Assert
        #expect(read == .differs(bpm: 96))
    }
}
