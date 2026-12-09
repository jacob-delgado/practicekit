import Testing
import Theory

struct VoicingTests {
    private static func way(_ symbol: String, _ id: String) throws -> Voicing {
        let chord = try #require(Chord(symbol: symbol))
        return try #require(ChordShapes.ways(toPlay: chord).first { $0.id == id })
    }

    @Test(arguments: [
        ("F", "barre-E", [Voicing.Barre(finger: 1, fret: 1, strings: 0...5)]),
        ("C", "barre-A", [Voicing.Barre(finger: 3, fret: 5, strings: 2...4)]),
        ("F", "small", [Voicing.Barre(finger: 1, fret: 1, strings: 4...5)]),
        ("C", "open", []),
    ])
    func oneFingerAcrossStringsAtOneFretIsABarre(
        symbol: String, id: String, barres: [Voicing.Barre]
    ) throws {
        // Arrange
        let way = try Self.way(symbol, id)

        // Act
        let found = way.barres

        // Assert
        #expect(found == barres)
    }

    @Test(arguments: [
        ("C", "open", "Open chord"), ("G", "capo-3-E", "E shape"),
        ("C", "power-A", "Power chord, root on the A string"),
        ("B", "power", "Power chord, root on the low E"),
        ("F", "small", "Four-string shape"),
        ("F", "barre-E", "E-shape barre"), ("C", "barre-A", "A-shape barre"),
        ("G", "open-324", "Open chord, fingers 3-2-4"), ("G", "open", "Open chord, fingers 2-1-3"),
        ("Bm", "small", "Four-string shape"), ("Bm", "barre-E", "Em-shape barre"),
        ("Bm", "barre-A", "Am-shape barre"), ("C7", "barre-E", "E7-shape barre"),
    ])
    func eachWayIsNamedForHowItIsPlayed(symbol: String, id: String, title: String) throws {
        // Act
        let way = try Self.way(symbol, id)

        // Assert
        #expect(way.title == title)
    }

    @Test(arguments: [
        (
            "F", "small",
            "First finger across fret 1, no full barre. Start your strum on the D string."
        ),
        (
            "C", "power-A",
            "C5: root (the note it's named for), fifth and octave: no third, so neither major nor minor. Lay your first finger lightly across the higher strings to mute them. For rock rhythm when the full chord is too much."
        ),
        (
            "A5", "power-A",
            "A5: root (the note it's named for), the A string open, fifth and octave: no third, so neither major nor minor. Lay your first finger lightly across the higher strings to mute them."
        ),
        (
            "G5", "power",
            "G5: root (the note it's named for), fifth and octave: no third, so neither major nor minor. Lay your first finger lightly across the higher strings to mute them."
        ),
        // Spelled as the chord it stands in for: C♯m's is C♯5, not D♭5.
        (
            "C♯m", "power",
            "C♯5: root (the note it's named for), fifth and octave: no third, so neither major nor minor. Lay your first finger lightly across the higher strings to mute them. For rock rhythm when the full chord is too much."
        ),
        ("G", "capo-3-E", "Sounds as G."),
        (
            "G", "open-324",
            "For changing to C: the ring and middle fingers keep their shape and move over one string."
        ),
        (
            "Bm", "small",
            "The open Am shape moved up 2 frets: your first finger takes the top string the nut played, and the other three make the Am shape. No barre to press. Start your strum on the D string."
        ),
        (
            "C", "barre-A",
            "Root on the A string at fret 3. The ring finger lies across the next three strings and mutes the top one; touch the low E with your first finger's tip to keep it quiet."
        ),
        (
            "B♭m", "small",
            "The open Am shape moved up 1 fret: your first finger takes the top string the nut played, and the other three make the Am shape. No barre to press. Start your strum on the D string."
        ),
    ])
    func aShapesNoteSaysWhatTheHandDoes(symbol: String, id: String, note: String) throws {
        // Act
        let way = try Self.way(symbol, id)

        // Assert
        #expect(way.note == note)
    }

    /// The low E and A strings are left out, so the strum starts below
    /// them, as the note says.
    @Test(arguments: ["F", "Fm", "F7", "Bm", "Cm", "B♭m", "E♭"])
    func aFourStringShapesStrumStartsOnTheDString(symbol: String) throws {
        // Act
        let way = try Self.way(symbol, "small")

        // Assert
        #expect(way.frets.firstIndex { $0 != nil } == 2, "\(way.chart)")
        #expect(way.note.hasSuffix("Start your strum on the D string."), "\(way.note)")
    }

    /// A major chord's four-string shape is the lower of the E shape's
    /// top four strings and the open D shape moved up: E♭ as xx1343, not
    /// at frets 11 to 13.
    @Test(arguments: [
        ("E♭", [nil, nil, 1, 3, 4, 3], [nil, nil, 1, 2, 4, 3]),
        ("C", [nil, nil, 10, 9, 8, 8], [nil, nil, 3, 2, 1, 1]),
        ("F", [nil, nil, 3, 2, 1, 1], [nil, nil, 3, 2, 1, 1]),
    ])
    func aMajorFourStringShapeIsTheLowerOfTwo(
        symbol: String, frets: [Int?], fingers: [Int?]
    )
        throws
    {
        // Act
        let way = try Self.way(symbol, "small")

        // Assert
        #expect(way.frets == frets)
        #expect(way.fingers == fingers)
    }

    /// A shape behind a capo is as easy as the open shape it is.
    @Test func aCapoShapeIsAsEasyAsItsOpenShape() throws {
        // Act
        let way = try Self.way("G", "capo-3-E")

        // Assert
        #expect(way.difficulty == 1)
    }

    /// The barre lower on the neck first, as a teacher gives them: Bm's
    /// Am shape at fret 2 before its Em shape at 7, F's E shape at fret 1
    /// before its A shape at 8.
    @Test(arguments: [
        ("Bm", ["barre-A", "barre-E"]), ("C", ["barre-A", "barre-E"]),
        ("F", ["barre-E", "barre-A"]),
    ])
    func theLowerBarreComesFirst(symbol: String, ids: [String]) throws {
        // Arrange
        let chord = try #require(Chord(symbol: symbol))

        // Act
        let barres = ChordShapes.ways(toPlay: chord).filter { $0.kind == .barre }

        // Assert
        #expect(barres.map(\.id) == ids)
    }

    /// A minor 7 chord with no open shape has nothing easier than a barre
    /// without a capo, so its first barre is what a song plays until a
    /// shape is chosen: the lower, the A shape, where a teacher starts it.
    @Test(arguments: [("Bm7", "x24232"), ("Cm7", "x35343"), ("C♯m7", "x46454")])
    func aMinorSeventhWithNothingEasierStartsOnTheLowerBarre(
        symbol: String, chart: String
    ) throws {
        // Arrange
        let chord = try #require(Chord(symbol: symbol))

        // Act
        let withoutACapo = ChordShapes.ways(toPlay: chord).filter { $0.capo == 0 }

        // Assert
        #expect(withoutACapo.map(\.id) == ["barre-A", "barre-E"])
        #expect(withoutACapo.first?.chart == chart)
    }

    @Test func gOffersTheThreeTwoFourFingeringBesideTheTwoOneThree() throws {
        // Arrange
        let chord = try #require(Chord(symbol: "G"))

        // Act
        let opens = ChordShapes.ways(toPlay: chord).filter { $0.kind == .open }

        // Assert: the 2-1-3 first, as before, and the 3-2-4 beside it
        #expect(opens.map(\.chart) == ["320003", "320003"])
        #expect(opens.map(\.fingers) == [[2, 1, nil, nil, nil, 3], [3, 2, nil, nil, nil, 4]])
    }

    @Test(arguments: [
        ("B7", "x21202", [nil, 2, 1, 3, nil, 4]),
        ("Bm", "xx4432", [nil, nil, 3, 4, 2, 1]),
        ("F♯m", "xx4222", [nil, nil, 3, 1, 1, 1]),
    ])
    func aChordsEasiestWayIsTheOneBeginnersLearn(
        symbol: String, chart: String, fingers: [Int?]
    ) throws {
        // Arrange
        let chord = try #require(Chord(symbol: symbol))

        // Act: without a capo, which would move the whole song
        let easiest = try #require(ChordShapes.ways(toPlay: chord).first { $0.capo == 0 })

        // Assert
        #expect(easiest.chart == chart)
        #expect(easiest.fingers == fingers)
    }

    @Test(arguments: [
        ("Bm", "x24432", [nil, 1, 3, 4, 2, 1]), ("F♯m", "244222", [1, 3, 4, 1, 1, 1]),
    ])
    func aMinorChordsSecondFretBarreIsOffered(
        symbol: String, chart: String, fingers: [Int?]
    ) throws {
        // Arrange
        let chord = try #require(Chord(symbol: symbol))

        // Act
        let barre = ChordShapes.ways(toPlay: chord).first { $0.chart == chart }

        // Assert
        #expect(barre?.kind == .barre)
        #expect(barre?.fingers == fingers)
    }
}

/// A chord's shape drawn as dots on the neck.
struct VoicingOnTheNeckTests {
    @Test func openCIsFiveDotsWithItsLowEMuted() throws {
        // Arrange
        let chord = try #require(Chord(symbol: "C"))
        let open = try #require(ChordShapes.ways(toPlay: chord).first { $0.id == "open" })

        // Act
        let dots = open.dotsOnTheNeck
        let muted = open.mutedStrings

        // Assert
        #expect(muted == [6])
        #expect(
            dots == [
                FretNote(string: 5, fret: 3, finger: 3), FretNote(string: 4, fret: 2, finger: 2),
                FretNote(string: 3, fret: 0, finger: nil), FretNote(string: 2, fret: 1, finger: 1),
                FretNote(string: 1, fret: 0, finger: nil),
            ])
    }

    /// A barre is drawn as one bar, as a chord box draws it, so the
    /// strings under it get no dots of their own.
    @Test(arguments: [
        ("F", "barre-E", ["5-3", "4-3", "3-2"]), ("D", "barre-A", ["5-5"]),
        ("C", "open", ["5-3", "4-2", "3-0", "2-1", "1-0"]),
    ])
    func theDotsBesideTheBarresLeaveOutTheStringsUnderThem(
        symbol: String, id: String, dots: [String]
    ) throws {
        // Arrange
        let chord = try #require(Chord(symbol: symbol))
        let way = try #require(ChordShapes.ways(toPlay: chord).first { $0.id == id })

        // Act
        let beside = way.dotsBesideTheBarres

        // Assert
        #expect(beside.map { "\($0.string)-\($0.fret)" } == dots)
    }

    /// A finger both chords press on the same string at the same fret
    /// stays down through the change: C to Am keeps the first and middle.
    @Test(arguments: [
        ("C", "open", "Am", "open", [1, 2]), ("G", "open", "C", "open", []),
        ("Am", "open", "E", "open", []), ("F", "barre-E", "Fm", "barre-E", [1, 3, 4]),
    ])
    func theFingersKeptDownAreThoseBothChordsPressAlike(
        from: String, fromID: String, to: String, toID: String, kept: [Int]
    ) throws {
        // Arrange
        let fromChord = try #require(Chord(symbol: from))
        let toChord = try #require(Chord(symbol: to))
        let first = try #require(ChordShapes.ways(toPlay: fromChord).first { $0.id == fromID })
        let second = try #require(ChordShapes.ways(toPlay: toChord).first { $0.id == toID })

        // Act
        let fingers = first.fingersKept(into: second)

        // Assert
        #expect(fingers == kept)
    }
}
