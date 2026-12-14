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

/// What the coach says of Key moved back for the test, and given back.
struct KeyForTheTestWordsTests {
    /// A minor, as the recording's key.
    private static var aMinor: ModalScale {
        get throws { ModalScale(home: try #require(PitchClass(name: "A")), mode: .aeolian) }
    }

    @Test func keyMovedBackIsSaidInFretsWithTheKeysAndWhatToUndo() throws {
        // Act
        let said = KeysBeforeTheTest.movedSaid(from: .up(1), recorded: try Self.aMinor)

        // Assert
        #expect(
            said
                == "Key was up 1 fret (B♭ minor): the band plays in its own key, A minor, for "
                + "the cold run. If you tuned or put a capo on to match, undo that first.")
    }

    @Test func keyMovedBackInAnUnknownKeyIsSaidInFrets() {
        // Act
        let said = KeysBeforeTheTest.movedSaid(from: .down(2), recorded: nil)

        // Assert
        #expect(
            said
                == "Key was down 2 frets: the band plays in its own key for the cold run. If "
                + "you tuned or put a capo on to match, undo that first.")
    }

    @Test func anOctaveAsksNothingOfTheGuitar() throws {
        // Act
        let said = KeysBeforeTheTest.movedSaid(from: .up(12), recorded: try Self.aMinor)

        // Assert
        #expect(
            said
                == "Key was an octave up: the band plays in its own key, A minor, for the cold run."
        )
    }

    @Test func keyGivenBackIsSaidWithWhatToRedo() throws {
        // Act
        let said = KeysBeforeTheTest.backSaid(.up(1), recorded: try Self.aMinor)

        // Assert
        #expect(
            said
                == "Key is back up 1 fret (B♭ minor), as you had it: tune or move your capo "
                + "back to match.")
    }

    @Test func anOctaveGivenBackAsksNothingOfTheGuitar() {
        // Act
        let said = KeysBeforeTheTest.backSaid(.down(12), recorded: nil)

        // Assert
        #expect(said == "Key is back an octave down, as you had it.")
    }
}
