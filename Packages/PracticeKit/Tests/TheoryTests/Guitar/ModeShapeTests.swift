import Testing
import Theory

/// Where a mode's position parts from its major's or minor's: each changed
/// note a fret from the note it changes, on the same string, except those
/// that sit better on another.
struct ModeShapeTests {
    private static func scale(_ key: String, _ type: ScaleType) throws -> Scale {
        Scale(key: try #require(PitchClass(name: key)), type: type)
    }

    @Test func aModeWhoseChangedNotesStayOnTheirStringsIsItsMajorsShape() throws {
        // Act
        let shape = Fretboard.modeShape(
            of: try Self.scale("A", .dorian), against: try Self.scale("A", .naturalMinor),
            in: .number(1))

        // Assert: each F♯ a fret above each F
        #expect(shape == ModeShape(frets: 0, moved: []))
    }

    @Test func aChangedNoteOnAnotherStringSaysWhereAndWhereItWouldBe() throws {
        // Act
        let shape = Fretboard.modeShape(
            of: try Self.scale("C", .lydian), against: try Self.scale("C", .major),
            in: .number(1))

        // Assert: the higher of two F♯s on the B string's fret 7, not a fret
        // above the G string's F at fret 10
        #expect(
            shape.moved == [
                ModeShape.Moved(
                    string: 2, fret: 7, insteadString: 3, insteadFret: 11, occurrence: 2, of: 2)
            ])
    }

    @Test func theMiddleOfThreeIsNamedAsIs() throws {
        // Act
        let shape = Fretboard.modeShape(
            of: try Self.scale("A", .phrygian), against: try Self.scale("A", .naturalMinor),
            in: .number(1))

        // Assert: the middle B♭ on the D string's fret 8, not the G string's 3
        #expect(
            shape.moved == [
                ModeShape.Moved(
                    string: 4, fret: 8, insteadString: 3, insteadFret: 3, occurrence: 2, of: 3)
            ])
    }

    @Test func aModePlayedAnOctaveFromItsMajorSaysHowFar() throws {
        // Act: D♭ Lydian's position 3 is played an octave up, as at the nut
        // it would stretch; D♭ major's isn't
        let shape = Fretboard.modeShape(
            of: try Self.scale("D♭", .lydian), against: try Self.scale("D♭", .major),
            in: .number(3))

        // Assert
        #expect(shape.frets == 12)
    }
}
