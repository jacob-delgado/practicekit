import Testing
import Theory

struct ChordTests {
    @Test(arguments: ["C", "Am", "F#m7", "Bbmaj7", "Dsus2", "E5", "G7", "Bm7♭5", "C6", "Gadd9"])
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

    @Test(arguments: [("H", "B"), ("H7", "B7"), ("hm", "Bm")])
    func aGermanHIsSuggestedAsB(written: String, meant: String) {
        // Act
        let suggestion = Chord.suggestion(for: written)

        // Assert
        #expect(suggestion?.symbol == meant)
    }

    @Test(arguments: ["G", "Q", "Hmaj9", ""])
    func nothingIsSuggestedForAChordOrForNonsense(symbol: String) {
        // Act & Assert
        #expect(Chord.suggestion(for: symbol) == nil)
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

    @Test func halfDiminishedReadsWrittenWithAPlainB() throws {
        // Act
        let chord = try #require(Chord(symbol: "Bm7b5"))

        // Assert
        #expect(chord.symbol == "Bm7♭5")
    }

    @Test(arguments: [
        ("B", ChordQuality.minor7Flat5, ["B", "D", "F", "A"]),
        ("C", .sixth, ["C", "E", "G", "A"]),
        ("C", .add9, ["C", "D", "E", "G"]),
        ("F♯", .minor7Flat5, ["F♯", "A", "C", "E"]),
        ("E♭", .sixth, ["E♭", "G", "B♭", "C"]),
    ])
    func newQualitiesAreSpelledByLetter(root: String, quality: ChordQuality, notes: [String]) {
        // Act
        let spelled = Spelling.chord(root: root, quality: quality)

        // Assert
        #expect(spelled == notes)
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

    @Test func everyShapesFretsAreWrittenOneWayForAPersonToRead() throws {
        // Arrange: C's open shape, and one past fret 9
        let ways = ChordShapes.ways(toPlay: try #require(Chord(symbol: "C")))
        let openShape = try #require(ways.first)
        let highShape = try #require(ways.first { $0.frets.contains { ($0 ?? 0) > 9 } })

        // Act
        let open = openShape.fretsByString
        let upTheNeck = highShape.fretsByString

        // Assert: both with a dash between strings
        #expect(open == "x-3-2-0-1-0")
        #expect(upTheNeck.split(separator: "-").count == 6)
    }

    @Test func noWayPutsAFingerOnAnOpenString() {
        // Arrange
        let chords = (0..<12).flatMap { root in
            ChordQuality.allCases.map { Chord(root: PitchClass(root), quality: $0) }
        }

        // Act
        let ways = chords.flatMap(ChordShapes.ways(toPlay:))

        // Assert
        for way in ways {
            for (fret, finger) in zip(way.frets, way.fingers) where fret == nil || fret == 0 {
                #expect(finger == nil, "\(way.id) \(way.chart)")
            }
        }
    }

    @Test(arguments: [("E5", "022xxx", [nil, 1, 2]), ("A5", "x022xx", [nil, nil, 1, 2])])
    func openPowerChordsAreFingeredOneAndTwo(
        symbol: String, chart: String, fingers: [Int?]
    )
        throws
    {
        // Arrange
        let chord = try #require(Chord(symbol: symbol))

        // Act
        let open = ChordShapes.ways(toPlay: chord).first { $0.chart == chart }

        // Assert
        #expect(open?.fingers.prefix(fingers.count).elementsEqual(fingers) == true)
    }

    @Test func aPowerChordCanHaveItsRootOnTheAString() throws {
        // Arrange
        let chord = try #require(Chord(symbol: "D5"))

        // Act
        let charts = ChordShapes.ways(toPlay: chord).map(\.chart)

        // Assert: x577xx as well as 10-12-12 on the low E
        #expect(charts.contains("x577xx"))
    }

    @Test(arguments: [("Am7", 2, "Bm7"), ("G", -2, "F"), ("B7", 1, "C7"), ("C", -1, "B")])
    func aChordMovedBySemitonesKeepsItsQuality(
        symbol: String, semitones: Int, moved: String
    )
        throws
    {
        // Arrange
        let chord = try #require(Chord(symbol: symbol))

        // Act
        let transposed = chord.transposed(by: KeyShift(semitones: semitones))

        // Assert
        #expect(transposed == Chord(symbol: moved))
    }

    @Test func aCapoShapeNamesTheOpenShapeAndItsChartTheCapo() throws {
        // Arrange
        let chord = try #require(Chord(symbol: "G"))

        // Act
        let way = try #require(ChordShapes.ways(toPlay: chord).first { $0.capo == 3 })

        // Assert: the open E shape behind a capo at fret 3
        #expect(way.kind == .capo(3, shape: try #require(Chord(symbol: "E"))))
        #expect(way.chart == "022100 · capo 3")
    }

    @Test func fMajorOffersEasierWaysThanTheFullBarre() throws {
        // Act
        let chord = try #require(Chord(symbol: "F"))
        let ways = ChordShapes.ways(toPlay: chord)

        // Assert
        let charts = Set(ways.map(\.chart))
        #expect(charts.contains("133211"), "the full E-shape barre")
        #expect(charts.contains("xx3211"), "the small F")
        #expect(
            ways.contains {
                $0.kind == .capo(1, shape: Chord(root: PitchClass(4), quality: .major))
                    && $0.title == "E shape"
            })
        #expect(ways.last?.kind == .barre)
        // A capo's shapes are as easy, but a capo moves the whole song.
        #expect(ways.first { $0.capo == 0 }?.chart == "xx3211", "the small F comes first")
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

    @Test(arguments: [
        ("Am", "A minor"), ("F♯dim", "F sharp diminished"), ("F/G", "F major over G"),
        ("Bm7♭5", "B minor seven flat five"), ("G7", "G seven"), ("D♭maj7", "D flat major seven"),
        ("E5", "E five"), ("Asus4", "A sus four"),
    ])
    func aChordIsSpokenInWords(symbol: String, said: String) throws {
        // Arrange: F/G is an F chord over a G bass
        let chord = try #require(Chord(symbol: String(symbol.prefix { $0 != "/" })))

        // Act
        let spoken = Spelling.spoken(chord: chord, as: symbol)

        // Assert
        #expect(spoken == said)
    }

    @Test(arguments: [
        ("V", "5"), ("♭VII", "flat 7"), ("vii°", "7"), ("iiø7", "2"), ("♭VImaj7", "flat 6"),
    ])
    func aNumeralIsSpokenAsADegree(numeral: String, said: String) {
        // Act & Assert
        #expect(Spelling.spoken(numeral: numeral) == said)
    }
}
