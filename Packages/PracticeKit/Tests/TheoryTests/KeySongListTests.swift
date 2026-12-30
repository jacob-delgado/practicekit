import Testing
import Theory

/// What a key's list of the person's songs in its notes says: what fits
/// over all of them, and where each one's home is.
struct KeySongListTests {
    /// Every song in a key's notes, its relative minor's and its modes'
    /// too, takes the minor pentatonic on the relative minor's home: the
    /// box 1 the Keys lessons lean on, where it sits for this key, and for
    /// E minor open too, where most beginners first learn it.
    @Test(arguments: [
        (
            7,
            "Over any of these, your minor pentatonic box 1 fits at fret 12 (or open, from fret 0): E minor pentatonic."
        ),
        (0, "Over any of these, your minor pentatonic box 1 fits at fret 5: A minor pentatonic."),
        (5, "Over any of these, your minor pentatonic box 1 fits at fret 10: D minor pentatonic."),
    ])
    func aKeysSongsTakeTheRelativeMinorsPentatonicBox(tonic: Int, said: String) {
        // Act
        let box = Key(PitchClass(tonic)).boxThatFitsItsSongs

        // Assert
        #expect(box == said)
    }

    /// A song in a key's notes on another home says what its home asks,
    /// as a D Mixolydian song in G major's list rests on D, not G.
    @Test(arguments: [
        (Mode.mixolydian, 2, "D Mixolydian: end phrases on D"),
        (.aeolian, 4, "E minor: end phrases on E"),
        (.ionian, 7, "G major"),
    ])
    func aSongInAKeysNotesSaysWhereItsHomeIs(mode: Mode, home: Int, said: String) {
        // Arrange: listed under G major
        let scale = ModalScale(home: PitchClass(home), mode: mode)

        // Act
        let listed = scale.listed(under: Key(PitchClass(7)).scale(on: .major))

        // Assert
        #expect(listed == said)
    }

    /// A home on a letter with no fret of its own says where it's played,
    /// as everywhere else on the page: F♯ major's E♯ Locrian rests on E♯,
    /// at F's fret.
    @Test func aSongOnAnOddHomeSaysWhereItsHomeIsPlayed() throws {
        // Arrange: E♯ Locrian, listed under F♯ major
        let fSharp = try #require(Key(named: "F♯"))
        let locrian = fSharp.mode(.locrian)

        // Act
        let listed = locrian.listed(under: fSharp.scale(on: .major))

        // Assert
        #expect(listed == "E♯ Locrian: end phrases on E♯ (played as F)")
    }

    /// The heading over the person's songs on the key's home, in other
    /// notes, says where an odd home is played.
    @Test(arguments: [
        ("C♭", "Your other songs on C♭ (played as B)"),
        ("G", "Your other songs on G"),
    ])
    func theOtherSongsOnAKeysHomeAreHeadedByItsHome(key: String, heading: String) throws {
        // Arrange
        let major = try #require(Key(named: key)).scale(on: .major)

        // Act
        let said = major.otherSongsOnItsHomeHeading

        // Assert
        #expect(said == heading)
    }
}
