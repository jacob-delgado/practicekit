import Testing
import Theory

struct ChordTests {
    @Test(arguments: ["C", "Am", "F#m7", "Bbmaj7", "Dsus2", "E5", "G7"])
    func symbolsReadAndWriteBack(symbol: String) throws {
        // Act
        let chord = try #require(Chord(symbol: symbol))

        // Assert
        #expect(
            chord.symbol
                == symbol.replacingOccurrences(of: "#", with: "♯").replacingOccurrences(
                    of: "Bb", with: "B♭"))
    }

    @Test(arguments: ["", "H", "Cmaj9", "7"])
    func nonsenseIsNotAChord(symbol: String) {
        // Act & Assert
        #expect(Chord(symbol: symbol) == nil)
    }

    @Test(arguments: [
        (8, ChordQuality.minor, "G♯m"), (1, .minor, "C♯m"), (3, .minor, "E♭m"),
        (10, .minor7, "B♭m7"), (6, .minor, "F♯m"), (8, .major, "A♭"), (1, .dominant7, "D♭7"),
        (6, .major, "F♯"), (1, .diminished, "C♯dim"), (10, .diminished, "A♯dim"),
    ])
    func rootsAreSpelledAsChartsWriteThem(root: Int, quality: ChordQuality, symbol: String) {
        // Act & Assert
        #expect(Chord(root: PitchClass(root), quality: quality).symbol == symbol)
    }

    @Test func aMinorHasItsThreeNotes() throws {
        // Arrange
        let chord = try #require(Chord(symbol: "Am"))

        // Act & Assert
        #expect([9, 0, 4].allSatisfy { chord.contains(PitchClass($0)) })
        #expect(!chord.contains(PitchClass(1)))
    }
}

struct ChordShapesTests {
    @Test func cMajorIsTheOpenChordFirst() throws {
        // Act
        let chord = try #require(Chord(symbol: "C"))
        let ways = ChordShapes.ways(toPlay: chord)

        // Assert
        #expect(ways.first?.chart == "x32010")
        #expect(ways.first?.difficulty == 1)
        #expect(ways.map(\.difficulty) == ways.map(\.difficulty).sorted())
    }

    @Test func fMajorOffersEasierWaysThanTheFullBarre() throws {
        // Act
        let chord = try #require(Chord(symbol: "F"))
        let ways = ChordShapes.ways(toPlay: chord)

        // Assert
        let charts = Set(ways.map(\.chart))
        #expect(charts.contains("133211"), "the full E-shape barre")
        #expect(charts.contains("xx3211"), "the small F")
        #expect(ways.contains { $0.kind == .capo(1) && $0.note.contains("open E") })
        #expect(ways.last?.kind == .barre)
        #expect(ways.first?.chart == "xx3211", "the small F comes first")
        #expect(ways.first { $0.kind == .power }?.isSubstitute == true)
    }

    @Test func everyFrettedNoteOfEveryWayBelongsToTheChord() throws {
        // Arrange
        let chords = (0..<12).flatMap { root in
            ChordQuality.allCases.map { Chord(root: PitchClass(root), quality: $0) }
        }
        let open = [40, 45, 50, 55, 59, 64]

        // Act & Assert
        for chord in chords {
            for way in ChordShapes.ways(toPlay: chord) {
                for (string, fret) in way.frets.enumerated() {
                    guard let fret else { continue }
                    #expect(
                        chord.contains(PitchClass(open[string] + fret + way.capo)),
                        "\(chord.symbol) \(way.id) \(way.chart)")
                }
            }
        }
    }

    @Test func everyCommonChordHasAWayToPlayIt() {
        // Act
        let missing = (0..<12).flatMap { root in
            [ChordQuality.major, .minor, .dominant7, .minor7, .power].map {
                Chord(root: PitchClass(root), quality: $0)
            }
        }
        .filter { ChordShapes.ways(toPlay: $0).isEmpty }

        // Assert
        #expect(missing.isEmpty)
    }

    @Test func eachWaySoundsWhereItIsPlayed() throws {
        // Act
        let chord = try #require(Chord(symbol: "E5"))
        let open = try #require(ChordShapes.ways(toPlay: chord).first)

        // Assert: E2 at 82.4 Hz is the lowest note
        #expect(abs((open.hertz.first ?? 0) - 82.41) < 0.01)
    }
}
