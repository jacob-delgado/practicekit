import Testing
import Theory

struct VoicingTests {
    private static func way(_ symbol: String, _ id: String) throws -> Voicing {
        let chord = try #require(Chord(symbol: symbol))
        return try #require(ChordShapes.ways(toPlay: chord).first { $0.id == id })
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
