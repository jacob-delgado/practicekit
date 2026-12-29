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
                "Dorian: minor with a raised 6th",
                "Lydian: major with a raised 4th",
                "Phrygian: minor with a flat 2nd",
                "Find a song’s mode by one chord",
                "Locrian, explained",
                "The family on the circle",
            ])
    }

    @Test func theFirstLessonNamesTheDronesCheckbox() {
        // Act
        let first = Self.onG[0]

        // Assert: the checkbox as the Modes view writes it on G
        #expect(
            first.text.hasPrefix(
                "Turn on A steady G (a drone) and play G major, then G major with its 7th lowered: G Mixolydian."
            ))
    }

    @Test(arguments: [0, 1, 6, 10])
    func aLessonToPlayAlongNamesTheCheckboxNotTheChords(home: Int) {
        // Act: a novice reads "play the chords" as strumming them
        let texts = TheoryLesson.modes(home: PitchClass(home)).map(\.text)

        // Assert
        #expect(texts.filter { $0.contains("Turn on Backing chords (Space)") }.count == 4)
        #expect(
            !texts.contains { $0.contains("Play the backing chords") || $0.contains("Play them") })
    }

    @Test func mixolydianIsMajorWithItsSeventhLoweredOnTheHomeShown() {
        // Act
        let onE = TheoryLesson.modes(home: PitchClass(4))

        // Assert
        #expect(
            Self.onG[1].text
                == "G Mixolydian is G major with F♯ lowered to F: the notes of C major, with G as home. Without major’s leading tone, F♯, a half step under G and pulling up to it, it sounds relaxed and bluesy: rock, blues and folk, as in Lynyrd Skynyrd’s “Sweet Home Alabama”, often heard as D Mixolydian. Turn on Backing chords (Space): G – F/G, an F chord over G in the bass. Play G Mixolydian over them and lean on F over the G chord; end each phrase on G."
        )
        #expect(
            onE[1].text.hasPrefix(
                "E Mixolydian is E major with D♯ lowered to D: the notes of A major, with E as home."
            ))
    }

    @Test func dorianIsMinorWithARaisedSixth() {
        // Act
        let onE = TheoryLesson.modes(home: PitchClass(4))

        // Assert
        #expect(
            Self.onG[2].text
                == "G Dorian is G minor with E♭ raised to E: the notes of F major, with G as home. Its raised 6th keeps it minor but warmer: Latin, funk and soul grooves between i and IV (Gm – C/G, a C chord over G in the bass), as in Santana’s “Oye Como Va”, in A Dorian. Turn on Backing chords (Space), play G Dorian over them, and land on E over the C chord, where the raised 6th is the chord’s 3rd."
        )
        #expect(
            onE[2].text.hasPrefix(
                "E Dorian is E minor with C raised to C♯: the notes of D major, with E as home."))
    }

    @Test func lydianIsMajorWithARaisedFourthOnTheHomeShown() {
        // Act
        let lydian = Self.onG[3]

        // Assert
        #expect(
            lydian.text.hasPrefix(
                "G Lydian is G major with C raised to C♯: the notes of D major, with G as home."))
        #expect(
            lydian.text.contains(
                "rubs a half step above B, the G chord’s 3rd; raised to C♯, it rings over the G chord instead"
            ))
        // and "Dreams" as a song often heard so, as it reads as A minor too
        #expect(lydian.text.contains("Fleetwood Mac’s “Dreams” is often heard as F Lydian"))
        #expect(
            lydian.text.hasSuffix(
                "Turn on Backing chords (Space): G – A/G, an A chord over G in the bass. Play G Lydian over them and lean on C♯ over the G chord."
            ))
        #expect(lydian.hear?.label == "Hear G Major, Then G Lydian")
        #expect(lydian.hear?.sound == .comparison(ModalScale(home: PitchClass(7), mode: .lydian)))
    }

    @Test func phrygianIsMinorWithAFlatSecondOnTheHomeShown() {
        // Act
        let phrygian = Self.onG[4]

        // Assert
        #expect(
            phrygian.text.hasPrefix(
                "G Phrygian is G minor with A lowered to A♭: the notes of E♭ major, with G as home."
            ))
        #expect(phrygian.text.contains("A♭, a half step above G"))
        // Spanish through its chord, as flamenco's own scale is another
        #expect(
            phrygian.text.contains(
                "and in Spanish-flavored guitar, from the A♭ chord a half step above home."))
        #expect(
            phrygian.text.hasSuffix(
                "Turn on Backing chords (Space): Gm – A♭/G, an A♭ chord over G in the bass. Play G Phrygian over them and let A♭ fall to G."
            ))
        #expect(phrygian.hear?.label == "Hear G Natural Minor, Then G Phrygian")
        #expect(
            phrygian.hear?.sound == .comparison(ModalScale(home: PitchClass(7), mode: .phrygian)))
    }

    /// Each mode a student drills names a song to hear it in and the
    /// song's own home, as the lesson is told on another, as Lydian names
    /// "Dreams"; a song heard more than one way is hedged.
    @Test func eachDrilledModesLessonNamesASongAndItsHome() {
        // Act
        let (mixolydian, dorian, phrygian) = (Self.onG[1], Self.onG[2], Self.onG[4])

        // Assert
        #expect(
            mixolydian.text.contains(
                "as in Lynyrd Skynyrd’s “Sweet Home Alabama”, often heard as D Mixolydian"))
        #expect(dorian.text.contains("Latin, funk and soul grooves"))
        #expect(dorian.text.contains("as in Santana’s “Oye Como Va”, in A Dorian"))
        #expect(phrygian.text.contains("as in Metallica’s “Wherever I May Roam”, in E Phrygian"))
    }

    @Test func theFamilyNamesTheParentKey() {
        // Act & Assert
        #expect(
            Self.onG[7].text.hasPrefix(
                "The key a mode shares its notes with is a shortcut for spelling, not for the sound: G Mixolydian has the same notes as C major,"
            ))
    }

    /// Two moves, told apart: around the arc the notes stay and home
    /// moves; along the row home stays and a note moves.
    @Test func theFamilyTellsTheArcAndTheRowInParagraphsOfTheirOwn() throws {
        // Act
        let paragraphs = Self.onG[7].text.components(separatedBy: "\n\n")

        // Assert
        try #require(paragraphs.count == 2)
        #expect(paragraphs[0].contains("Around the arc the notes stay and home moves"))
        #expect(paragraphs[1].hasPrefix("Along the row of modes home stays and one note moves"))
    }

    @Test func theChordRulesSayWhichKindOfSongTheyHoldFor() throws {
        // Act
        let rules = try #require(Self.onG.first { $0.id == "modes.song-by-one-chord" })

        // Assert: each chord named on home, said to be major, the II and
        // IV against the minor chords the key has there; and plain minor
        // told by its ♭VI and minor iv, as Dorian and Phrygian have a
        // ♭VII too
        #expect(
            rules.text.contains(
                "In a major song on G, an F major chord (♭VII, a whole step below home) means Mixolydian, and an A major chord (II, a whole step above, where major has Am) means Lydian when it rocks back to G; if it moves on to D, it’s only leading to V. In a minor song on G, a C major chord (IV, where minor has Cm) means Dorian, and an A♭ major chord (♭II, a half step above) means Phrygian; an E♭ major chord (♭VI) beside a Cm chord (iv), with neither of those, is plain minor."
            ))
    }

    /// A minor song's major V, D in G minor, holds a note outside minor,
    /// so a student hunting for the mode's chord would take it for one.
    @Test func theChordRulesSayAMinorSongsMajorFiveIsNoMode() throws {
        // Act
        let rules = try #require(Self.onG.first { $0.id == "modes.song-by-one-chord" })

        // Assert
        #expect(
            rules.text.contains(
                "is plain minor. A major V in a minor song, a D major chord, is only minor’s pull home, not a mode."
            ))
    }

    @Test func theChordRulesNameTheChordsOnABlackKeyHome() throws {
        // Act
        let rules = try #require(
            TheoryLesson.modes(home: PitchClass(6)).first { $0.id == "modes.song-by-one-chord" })

        // Assert: by letter from F♯, as F♯ major and minor write it
        #expect(rules.text.contains("an E major chord (♭VII, a whole step below home)"))
        #expect(
            rules.text.contains("a G♯ major chord (II, a whole step above, where major has G♯m)"))
        #expect(rules.text.contains("a G major chord (♭II, a half step above)"))
    }

    @Test func theChordRulesNeedNoDoubleSharpOrFlatOnAnyHome() {
        // Act
        let texts = (0..<12).flatMap { TheoryLesson.modes(home: PitchClass($0)) }
            .filter { $0.id == "modes.song-by-one-chord" }.map(\.text)

        // Assert
        #expect(texts.count == 12)
        #expect(!texts.joined().contains { "𝄪𝄫".contains($0) })
    }

    @Test func locrianSaysWhatItLowers() throws {
        // Act
        let locrian = try #require(Self.onG.first { $0.id == "modes.locrian" })

        // Assert: and the half-diminished sign the chord row shows
        #expect(locrian.text.hasPrefix("Locrian is minor with its 2nd and 5th lowered,"))
        #expect(locrian.text.contains("written m7♭5 or ø7 (half-diminished) in a chord chart"))
    }

    @Test func theFamilyIsSpelledAsItsKeyIs() {
        // Act: home D♭, whose Mixolydian has G♭ major's notes
        let onDFlat = TheoryLesson.modes(home: PitchClass(1))

        // Assert
        #expect(
            onDFlat[7].text.contains(
                "over a drone on A♭, G♭ major’s notes from A♭ sound like A♭ Dorian"))
    }

    @Test func fiveLessonsCanBeHeard() {
        // Act
        let labels = Self.onG.map { $0.hear?.label }

        // Assert
        #expect(
            labels == [
                "Hear G Major, Then G Mixolydian", "Hear G Mixolydian over Its Chords",
                "Hear G Natural Minor, Then G Dorian", "Hear G Major, Then G Lydian",
                "Hear G Natural Minor, Then G Phrygian", nil, nil, nil,
            ])
    }
}
