import Library
import Testing

struct TempoCorrectionTests {
    @Test(arguments: [
        (heard: 90.0, speed: 0.75, tempo: 120.0),
        (heard: 120, speed: 1, tempo: 120),
        (heard: 61, speed: 0.5, tempo: 122),
        (heard: 100, speed: 0.7, tempo: 143),
        (heard: 70.5, speed: 0.75, tempo: 94),
    ])
    func aTempoTappedAlongASlowedSongIsItsTempoAtFullSpeed(
        heard: Double, speed: Double, tempo: Double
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
        (found: 92.0, offered: [TempoCorrection.halve, .double]),
        (found: 160, offered: [.halve, .third]),
        (found: 60, offered: [.double, .triple]),
        (found: 240, offered: [.halve, .third]),
    ])
    func onlyCorrectionsToATempoASongCanHaveAreOffered(
        found: Double, offered: [TempoCorrection]
    ) {
        // Act
        let corrections = TempoCorrection.offered(for: found)

        // Assert
        #expect(corrections == offered)
    }

    @Test func withNoTempoFoundOnlyTappingIsOffered() {
        // Act
        let corrections = TempoCorrection.offered(for: nil)

        // Assert
        #expect(corrections.isEmpty)
    }
}
