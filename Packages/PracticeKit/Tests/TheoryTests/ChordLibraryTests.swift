import Testing
import Theory

struct ChordLibraryTests {
    private static let openStrings = [40, 45, 50, 55, 59, 64]

    private static func pitches(_ entry: ChordVoicing) -> [Int] {
        zip(openStrings, entry.voicing.frets).compactMap { open, fret in fret.map { open + $0 } }
    }

    @Test func everyVoicingSoundsItsChordAndNothingElse() {
        // Act & Assert: every note belongs; every note is there, except that
        // a four-note chord may leave out its fifth, as guitarists do.
        for entry in ChordLibrary.all {
            let label = "\(entry.name) \(entry.voicing.chart)"
            let chord = entry.chord
            let sounding = Set(Self.pitches(entry).map { PitchClass($0) })
            var notes = Set(chord.intervalsFromRoot.map { PitchClass(chord.root.value + $0) })
            if let bass = entry.bass { notes.insert(bass) }
            #expect(sounding.isSubset(of: notes), "extra note: \(label)")
            let fifth = PitchClass(chord.root.value + 7)
            let optional: Set<PitchClass> = chord.intervalsFromRoot.count >= 4 ? [fifth] : []
            #expect(notes.subtracting(optional).isSubset(of: sounding), "missing note: \(label)")
        }
    }

    @Test func theRootOrTheSlashBassIsTheLowestNote() {
        // Act & Assert
        for entry in ChordLibrary.all {
            let lowest = Self.pitches(entry).min().map { PitchClass($0) }
            #expect(
                lowest == (entry.bass ?? entry.chord.root), "\(entry.name) \(entry.voicing.chart)")
        }
    }

    @Test func everyVoicingIsPlayableByOneHand() {
        // Act & Assert
        for entry in ChordLibrary.all {
            let label = "\(entry.name) \(entry.voicing.chart)"
            let pairs = zip(entry.voicing.frets, entry.voicing.fingers)
            let pressed = pairs.compactMap { pair in pair.0.flatMap { $0 > 0 ? ($0, pair.1) : nil }
            }
            let frets = pressed.map(\.0)
            #expect((frets.max() ?? 0) - (frets.min() ?? 0) <= 3, "span: \(label)")
            #expect((frets.max() ?? 0) <= ChordLibrary.lastFret, "too high: \(label)")
            #expect(
                pressed.allSatisfy { $0.1.map { (1...4).contains($0) } == true }, "finger: \(label)"
            )
            // A finger presses one fret, across one or more strings.
            let fretsByFinger = Dictionary(grouping: pressed, by: { $0.1 ?? 0 }).mapValues {
                Set($0.map(\.0))
            }
            #expect(
                fretsByFinger.values.allSatisfy { $0.count == 1 }, "one fret a finger: \(label)")
        }
    }

    @Test func noOpenOrMutedStringHasAFinger() {
        // Act & Assert
        for entry in ChordLibrary.all {
            for (fret, finger) in zip(entry.voicing.frets, entry.voicing.fingers)
            where fret == nil || fret == 0 {
                #expect(finger == nil, "\(entry.name) \(entry.voicing.chart)")
            }
        }
    }

    @Test func everyRootHasEveryKeysChordAndItsSevenths() {
        // Arrange
        let qualities: [ChordQuality] = [
            .major, .minor, .diminished, .dominant7, .minor7, .major7, .minor7Flat5, .sus2, .sus4,
            .power,
        ]

        // Act & Assert
        for root in 0..<12 {
            for quality in qualities {
                let chord = Chord(root: PitchClass(root), quality: quality)
                #expect(!ChordLibrary.voicings(of: chord).isEmpty, "\(chord.symbol)")
            }
        }
    }

    @Test func sixthsAddNinesAndSlashChordsAreIncluded() {
        // Act
        let names = Set(ChordLibrary.all.map(\.name))

        // Assert
        #expect(names.isSuperset(of: ["C6", "A6", "Cadd9", "Gadd9", "D/F♯", "G/B", "C/E", "E/G♯"]))
    }

    @Test(arguments: [
        ("Bm7♭5", "x2323x"), ("F", "133211"), ("Bm", "x24432"), ("C", "x32010"), ("Bdim", "x2343x"),
    ])
    func familiarShapesAreWhereGuitaristsKnowThem(name: String, chart: String) {
        // Act
        let charts = ChordLibrary.all.filter { $0.name == name }.map(\.voicing.chart)

        // Assert
        #expect(charts.contains(chart))
    }

    @Test func movableShapesReachTheTwentiethFretButNoFurther() {
        // Act
        let highest = ChordLibrary.all.map(\.highestFret).max()

        // Assert
        #expect(highest == 20)
    }
}
