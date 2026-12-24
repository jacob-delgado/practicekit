import AudioEngine
import Testing

struct VolumeNudgeTests {
    @Test(arguments: [(VolumeNudge.quieter, Float(0.45)), (.louder, 0.55)])
    func aPressMovesTheVolumeFivePercent(nudge: VolumeNudge, expected: Float) {
        // Act
        let volume = nudge.volume(from: 0.5)

        // Assert
        #expect(abs(volume - expected) < 1e-6)
    }

    /// A volume the slider left between stops moves to the next stop, so
    /// a press always lands on a whole 5%: from 82%, 80% or 85%, never
    /// 77% or 87%.
    @Test(arguments: [(VolumeNudge.quieter, Float(0.8)), (.louder, 0.85)])
    func aPressFromBetweenStopsLandsOnTheNext(nudge: VolumeNudge, expected: Float) {
        // Act
        let volume = nudge.volume(from: 0.82)

        // Assert
        #expect(abs(volume - expected) < 1e-6)
    }

    /// Silence is a stop: a press from just above it reaches it, and
    /// never says "0%" with the song still heard.
    @Test func quieterFromJustAboveSilenceIsSilence() {
        // Act
        let volume = VolumeNudge.quieter.volume(from: 0.02)

        // Assert
        #expect(volume == 0)
    }

    @Test(arguments: [(VolumeNudge.quieter, Float(0)), (.louder, 1)])
    func neverPastSilenceOrFullVolume(nudge: VolumeNudge, end: Float) {
        // Act
        let volume = nudge.volume(from: end)

        // Assert
        #expect(volume == end)
    }

    /// Twenty presses from full volume reach silence, one stop each, as
    /// the sums of a twentieth add up in a float.
    @Test func twentyPressesQuieterFromFullVolumeReachSilence() {
        // Arrange
        var volume: Float = 1

        // Act
        var stops: [Float] = []
        for _ in 0..<20 {
            volume = VolumeNudge.quieter.volume(from: volume)
            stops.append(volume)
        }

        // Assert
        let percents = stops.map { Int(($0 * 100).rounded()) }
        #expect(percents == Array(stride(from: 95, through: 0, by: -5)))
    }
}
