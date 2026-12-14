import Practice
import Testing
import Theory

/// Where Key was before a step's song was set up for a run that tests
/// it, kept by the session and given back after.
struct KeysBeforeTheTestTests {
    @Test func aSetUpThatMovesKeyKeepsWhereItWas() {
        // Arrange
        var keys = KeysBeforeTheTest()

        // Act
        keys.setUp(from: .up(1), onStep: 2)

        // Assert
        #expect(keys.before(onStep: 2) == .up(1))
    }

    @Test func aSetUpAgainWithKeyAlreadyTheSongsOwnKeepsWhereItWasBefore() {
        // Arrange: moved from up 1 as the step began
        var keys = KeysBeforeTheTest()
        keys.setUp(from: .up(1), onStep: 2)

        // Act: set up again, Key now the song's own
        keys.setUp(from: .none, onStep: 2)

        // Assert
        #expect(keys.before(onStep: 2) == .up(1))
    }

    @Test func playedWithKeyStillTheSongsOwnKeyGoesBackOnce() {
        // Arrange
        var keys = KeysBeforeTheTest()
        keys.setUp(from: .down(2), onStep: 2)

        // Act
        let back = keys.giveBack(onStep: 2, keyNow: .none)
        let again = keys.giveBack(onStep: 2, keyNow: .none)

        // Assert
        #expect(back == .down(2))
        #expect(again == nil)
        #expect(keys.givenBack(onStep: 2) == .down(2))
        #expect(keys.before(onStep: 2) == nil)
    }

    @Test func aKeyMovedSinceTheSetUpStays() {
        // Arrange
        var keys = KeysBeforeTheTest()
        keys.setUp(from: .up(1), onStep: 2)

        // Act: the person moved Key down a fret since
        let back = keys.giveBack(onStep: 2, keyNow: .down(1))

        // Assert
        #expect(back == nil)
        #expect(keys.givenBack(onStep: 2) == nil)
    }

    @Test func eachStepKeepsItsOwn() {
        // Arrange
        var keys = KeysBeforeTheTest()
        keys.setUp(from: .up(1), onStep: 2)

        // Act
        let other = keys.giveBack(onStep: 4, keyNow: .none)

        // Assert
        #expect(other == nil)
        #expect(keys.before(onStep: 2) == .up(1))
    }
}
