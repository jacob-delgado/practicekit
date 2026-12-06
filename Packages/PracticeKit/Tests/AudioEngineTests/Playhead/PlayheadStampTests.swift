import AudioEngine
import Testing

struct PlayheadStampTests {
    private static func stamp(rate: Double, hostSeconds: Double? = 10) -> PlayheadStamp {
        PlayheadStamp(
            playhead: Playhead(frame: 1_000, rate: rate), hostSeconds: hostSeconds,
            sampleRate: 1_000)
    }

    @Test func itMovesOnFromWhenItWasHeardAtItsRate() {
        // Arrange: at half speed
        let stamp = Self.stamp(rate: 0.5)

        // Act: an eighth of a second later
        let frame = stamp.frame(atHost: 10.125)

        // Assert: 125 output frames, half as many song frames
        #expect(frame == 1_062.5)
    }

    @Test func itNeverGoesBackBeforeItsStamp() {
        // Arrange
        let stamp = Self.stamp(rate: 1)

        // Act
        let frame = stamp.frame(atHost: 9.9)

        // Assert
        #expect(frame == 1_000)
    }

    @Test func aStampLeftWithoutANewOneStopsMovingOn() {
        // Arrange
        let stamp = Self.stamp(rate: 1)

        // Act: a second without a new stamp
        let frame = stamp.frame(atHost: 11)

        // Assert
        #expect(frame == 1_000 + PlayheadStamp.longestReach * 1_000)
    }

    @Test func aPausedPlayheadStandsStill() {
        // Arrange
        let stamp = Self.stamp(rate: 0)

        // Act
        let frame = stamp.frame(atHost: 10.1)

        // Assert
        #expect(frame == 1_000)
    }

    @Test func offlineTheFrameIsHeardAsRendered() {
        // Arrange: no host time to carry on from
        let stamp = Self.stamp(rate: 1, hostSeconds: nil)

        // Act
        let frame = stamp.frame(atHost: 10.1)

        // Assert
        #expect(frame == 1_000)
    }
}
