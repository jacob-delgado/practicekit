import Testing
import Theory

struct ModeLessonsTests {
    private static let onG = TheoryLesson.modes(home: PitchClass(7))

    @Test func theChapterRunsFromOneNoteChangedToTheFamily() {
        // Act & Assert
        #expect(
            Self.onG.map(\.title) == [
                "Same home, one note changed",
                "Mixolydian: major with a flat 7th",
                "Dorian: minor with a natural 6th",
                "Find a song’s mode by one chord",
                "Lydian and Phrygian: the brightest and darkest you’ll drill",
                "Locrian, explained",
                "The family on the circle",
            ])
    }

    @Test func mixolydianIsMajorWithItsSeventhLoweredOnTheHomeShown() {
        // Act
        let onE = TheoryLesson.modes(home: PitchClass(4))

        // Assert
        #expect(
            Self.onG[1].text
                == "G Mixolydian is G major with F♯ lowered to F: the notes of C major, with G as home. Without major's leading tone, F♯, a half step under G and pulling up to it, it sounds relaxed and bluesy: rock, blues and folk. Play the backing chords (G – F/G, an F chord over G in the bass) and land on F over the G chord."
        )
        #expect(
            onE[1].text.hasPrefix(
                "E Mixolydian is E major with D♯ lowered to D: the notes of A major, with E as home."
            ))
    }

    @Test func dorianIsMinorWithANaturalSixth() {
        // Act
        let onE = TheoryLesson.modes(home: PitchClass(4))

        // Assert
        #expect(
            Self.onG[2].text
                == "G Dorian is G minor with E♭ raised to E: the notes of F major, with G as home. Its natural 6th keeps it minor but warmer: funk and soul grooves between i and IV (Gm – C/G, a C chord over G in the bass)."
        )
        #expect(
            onE[2].text.hasPrefix(
                "E Dorian is E minor with C raised to C♯: the notes of D major, with E as home."))
    }

    @Test func lydianAndPhrygianNameTheirNotesOnTheHomeShown() {
        // Act & Assert
        #expect(
            Self.onG[4].text
                == "Lydian raises major’s 4th: bright and floating (G Lydian has C♯). Phrygian lowers minor’s 2nd: dark and tense (G Phrygian has A♭). Locrian, darker still, comes next."
        )
    }

    @Test func theFamilyNamesTheParentKey() {
        // Act & Assert
        #expect(
            Self.onG[6].text.hasPrefix(
                "A shortcut for spelling, not for the sound: G Mixolydian has the same notes as C major,"
            ))
    }

    @Test func theChordRulesSayWhichKindOfSongTheyHoldFor() throws {
        // Act
        let rules = try #require(Self.onG.first { $0.id == "modes.song-by-one-chord" })

        // Assert: a ♭VII in a minor song is plain minor, not Mixolydian
        #expect(
            rules.text.contains(
                "In a major song, a major ♭VII means Mixolydian and a major II means Lydian. In a minor song, a major IV means Dorian and a ♭II means Phrygian, while a ♭VII is plain minor."
            ))
    }

    @Test func locrianSaysWhatItLowers() throws {
        // Act
        let locrian = try #require(Self.onG.first { $0.id == "modes.locrian" })

        // Assert
        #expect(locrian.text.hasPrefix("Locrian is minor with its 2nd and 5th lowered,"))
    }

    @Test func theFamilyIsSpelledAsItsKeyIs() {
        // Act: home D♭, whose Mixolydian has G♭ major's notes
        let onDFlat = TheoryLesson.modes(home: PitchClass(1))

        // Assert
        #expect(
            onDFlat[6].text.contains(
                "over a drone on A♭, G♭ major’s notes from A♭ sound like A♭ Dorian"))
    }

    @Test func threeLessonsCanBeHeard() {
        // Act
        let labels = Self.onG.map { $0.hear?.label }

        // Assert
        #expect(
            labels == [
                "Hear G Major, Then G Mixolydian", "Hear G Mixolydian Over Its Chords",
                "Hear G Minor, Then G Dorian", nil, nil, nil, nil,
            ])
    }
}
