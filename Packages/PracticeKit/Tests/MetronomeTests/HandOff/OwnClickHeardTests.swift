import Metronome
import Testing

/// One song's own click heard at a time, of several on in windows of
/// their own.
struct OwnClickHeardTests {
    private final class Song {}

    @Test func aSecondSongsOwnClickComingOnIsHeardAndTheFirstHeld() {
        // Arrange: the first's own click heard
        let (first, second) = (Song(), Song())
        var ownClick = OwnClickHeard<Song>()
        _ = ownClick.choose(among: [first])

        // Act: the second's comes on, ⌘K in its window
        let heard = ownClick.choose(among: [first, second])

        // Assert
        #expect(heard === second)
    }

    @Test func theOneHeardStaysHeardUntilAnotherComesOn() {
        // Arrange: the second's own click came on last
        let (first, second) = (Song(), Song())
        var ownClick = OwnClickHeard<Song>()
        _ = ownClick.choose(among: [second])
        _ = ownClick.choose(among: [first, second])

        // Act: asked again, nothing changed
        let heard = ownClick.choose(among: [first, second])

        // Assert
        #expect(heard === first)
    }

    @Test func whenTheOneHeardGoesTheOneHeldIsHeardAgain() {
        // Arrange: the second's own click heard over the first's
        let (first, second) = (Song(), Song())
        var ownClick = OwnClickHeard<Song>()
        _ = ownClick.choose(among: [first])
        _ = ownClick.choose(among: [first, second])

        // Act: the second pauses
        let heard = ownClick.choose(among: [first])

        // Assert
        #expect(heard === first)
    }

    @Test func withNoOwnClickOnNoneIsHeard() {
        // Arrange
        let song = Song()
        var ownClick = OwnClickHeard<Song>()
        _ = ownClick.choose(among: [song])

        // Act
        let heard = ownClick.choose(among: [])

        // Assert
        #expect(heard == nil)
    }
}
