import Testing
import Theory

struct VoicingTests {
    private static func way(_ symbol: String, _ id: String) throws -> Voicing {
        let chord = try #require(Chord(symbol: symbol))
        return try #require(ChordShapes.ways(toPlay: chord).first { $0.id == id })
    }

    @Test(arguments: [
        ("F", "barre-E", [Voicing.Barre(finger: 1, fret: 1, strings: 0...5)]),
        (
            "C", "barre-A",
            [
                Voicing.Barre(finger: 1, fret: 3, strings: 1...5),
                Voicing.Barre(finger: 3, fret: 5, strings: 2...4),
            ]
        ),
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
        ("C", "open", "Open chord"), ("G", "capo-3-E", "E shape, capo 3"),
        ("C", "power-A", "C5 power chord"), ("F", "small", "Four-string shape"),
        ("F", "barre-E", "E-shape barre"), ("C", "barre-A", "A-shape barre"),
    ])
    func eachWayIsNamedForHowItIsPlayed(symbol: String, id: String, title: String) throws {
        // Act
        let way = try Self.way(symbol, id)

        // Assert
        #expect(way.title == title)
    }

    @Test(arguments: [
        ("F", "small", "First finger across fret 1, no full barre."),
        (
            "C", "power-A",
            "Root, fifth and octave, from the A string. For rock rhythm when the full chord is too much."
        ),
        ("A5", "power-A", "Root, fifth and octave, from the open A string."),
        ("G5", "power", "Root, fifth and octave, from the low E string."),
    ])
    func aShapesNoteSaysWhatTheHandDoes(symbol: String, id: String, note: String) throws {
        // Act
        let way = try Self.way(symbol, id)

        // Assert
        #expect(way.note == note)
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
}
