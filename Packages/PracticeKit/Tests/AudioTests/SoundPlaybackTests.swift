import Audio
import Testing

/// One sound of several heard at a time, until stopped or played to its end.
struct SoundPlaybackTests {
    @Test func aSoundThatPlaysToItsEndStops() {
        // Arrange
        let playback = SoundPlayback.playing("Take A")

        // Act
        let after = playback.ended("Take A")

        // Assert: Play is offered again, not Stop
        #expect(after == .stopped)
        #expect(after.sound == nil)
    }

    @Test func theEndOfASoundStoppedForAnotherLeavesThatOnePlaying() {
        // Arrange: Take A stopped as Take B started, A's end said after
        let playback = SoundPlayback.playing("Take B")

        // Act
        let after = playback.ended("Take A")

        // Assert
        #expect(after == .playing("Take B"))
    }
}
