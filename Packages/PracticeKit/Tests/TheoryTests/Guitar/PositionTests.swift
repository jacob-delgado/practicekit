import Testing
import Theory

/// Every position of every scale on every key, checked note by note: the
/// notes it shows, the run they make, and the fingers it asks for.
struct PositionTests {
    private struct Case: CustomTestStringConvertible, Sendable {
        let scale: Scale
        let position: ScalePosition
        var testDescription: String { "\(scale.name), \(position.name)" }
    }

    private static let cases: [Case] = (0..<12).flatMap { key in
        ScaleType.allCases.flatMap { type in
            ([ScalePosition.open] + ScalePosition.numbered).map {
                Case(scale: Scale(key: PitchClass(key), type: type), position: $0)
            }
        }
    }

    private static func strings(_ notes: [FretNote]) -> [[FretNote]] {
        (1...6).map { string in notes.filter { $0.string == string }.sorted { $0.fret < $1.fret } }
    }

    @Test func everyNoteIsInTheScaleAndOnTheNeckOnce() {
        // Act
        let positions = Self.cases.map {
            ($0, Fretboard.notes(of: $0.scale, in: $0.position).inPosition)
        }

        // Assert
        for (each, notes) in positions {
            #expect(
                notes.allSatisfy {
                    each.scale.contains(Fretboard.pitch(string: $0.string, fret: $0.fret))
                }, "\(each.testDescription)")
            #expect(
                Set(notes.map { [$0.string, $0.fret] }).count == notes.count,
                "\(each.testDescription)")
            #expect(notes.allSatisfy { (0...19).contains($0.fret) }, "\(each.testDescription)")
        }
    }

    @Test func fingersRiseAlongEachStringAndLeaveOpenStringsOpen() {
        // Act
        let positions = Self.cases.map {
            ($0, Fretboard.notes(of: $0.scale, in: $0.position).inPosition)
        }

        // Assert
        for (each, notes) in positions {
            #expect(
                notes.allSatisfy { ($0.fret == 0) == ($0.finger == nil) }, "\(each.testDescription)"
            )
            #expect(
                notes.compactMap(\.finger).allSatisfy { (1...4).contains($0) },
                "\(each.testDescription)")
            for string in Self.strings(notes) {
                let fingers = string.compactMap(\.finger)
                #expect(
                    zip(fingers, fingers.dropFirst()).allSatisfy { $0 < $1 },
                    "\(each.testDescription) \(string.map(\.fret))")
            }
        }
    }

    @Test func eachStringIsOneFingerAFretFromWhereTheHandIs() {
        // Act
        let numbered = Self.cases.filter { $0.position != .open }

        // Assert: every note of a string sits under the finger one finger a
        // fret from one place, save a string stretched two whole steps
        for each in numbered {
            let notes = Fretboard.notes(of: each.scale, in: each.position).inPosition
            for string in Self.strings(notes) {
                let frets = string.map(\.fret)
                guard let lowest = frets.first, let highest = frets.last, highest - lowest < 4
                else { continue }
                let places = Set(string.compactMap { note in note.finger.map { note.fret - $0 } })
                #expect(places.count == 1, "\(each.testDescription) \(frets)")
            }
        }
    }

    @Test func theHandMovesUpWhereAStringPassesTheLittleFinger() throws {
        // Arrange
        let aMinor = Scale(key: try #require(PitchClass(name: "A")), type: .minorPentatonic)

        // Act
        let notes = Fretboard.notes(of: aMinor, in: .number(3)).inPosition

        // Assert: box 3's B string, frets 10 and 13, is fingers 1 and 4, not
        // 2 and 4 from fret 9; the high E string then 1 and 3
        let fingers = { (string: Int) in notes.filter { $0.string == string }.map(\.finger) }
        #expect(fingers(2) == [1, 4])
        #expect(fingers(1) == [1, 3])
    }

    @Test func aNumberedPositionNeverUsesAnOpenString() {
        // Act
        let numbered = Self.cases.filter { $0.position != .open }

        // Assert: open strings are the open position's; a box that would
        // reach the nut is played an octave up
        for each in numbered {
            let notes = Fretboard.notes(of: each.scale, in: each.position).inPosition
            #expect(notes.allSatisfy { $0.fret > 0 }, "\(each.testDescription)")
        }
    }

    @Test func noStringStretchesFourFretsNearTheNut() {
        // Act
        let numbered = Self.cases.filter { $0.position != .open }

        // Assert: frets 1 to 5 under one hand is past a novice's reach; a
        // note goes past the box instead, or the position an octave up
        for each in numbered {
            let notes = Fretboard.notes(of: each.scale, in: each.position).inPosition
            for string in Self.strings(notes) {
                guard let low = string.first?.fret, let high = string.last?.fret else { continue }
                #expect(high - low < 4 || low >= 5, "\(each.testDescription), string \(string)")
            }
        }
    }

    @Test func aSevenNotePositionAtTheNutIsPlayedAnOctaveUpInItsShape() throws {
        // Arrange: F natural minor's box 1 starts at fret 1, so its reach
        // back for G would be the open G string
        let fMinor = Scale(key: try #require(PitchClass(name: "F")), type: .naturalMinor)
        let aMinor = Scale(key: try #require(PitchClass(name: "A")), type: .naturalMinor)

        // Act
        let shift = Fretboard.shift(from: aMinor, in: .number(1), to: fMinor, in: .number(1))

        // Assert: A natural minor's shape, from fret 12
        #expect(shift == 8)
    }

    @Test func aBoxThatWouldReachTheNutIsPlayedAnOctaveUp() throws {
        // Arrange
        let aMinor = Scale(key: try #require(PitchClass(name: "A")), type: .minorPentatonic)

        // Act
        let frets = Fretboard.frets(of: aMinor, in: .number(4))

        // Assert: box 4 from the E at fret 12, not from the open E
        #expect(frets == 12...15)
    }

    @Test func aNumberedPositionMissesNoNoteOfItsRun() {
        // Act
        let numbered = Self.cases.filter { $0.position != .open && $0.scale.type != .blues }

        // Assert: two notes a string for a pentatonic, two or three for a
        // seven-note scale, and every note of the scale from the lowest to
        // the highest
        for each in numbered {
            let notes = Fretboard.notes(of: each.scale, in: each.position).inPosition
            let perString = each.scale.type.intervals.count == 7 ? 2...3 : 2...2
            #expect(
                Self.strings(notes).allSatisfy { perString.contains($0.count) },
                "\(each.testDescription)")
            let pitches = Set(notes.map { Fretboard.midi(string: $0.string, fret: $0.fret) })
            let low = pitches.min() ?? 0, high = pitches.max() ?? 0
            let missing = (low...high).filter {
                each.scale.contains(PitchClass($0)) && !pitches.contains($0)
            }
            #expect(missing.isEmpty, "\(each.testDescription) misses \(missing)")
        }
    }

    @Test func aSevenNotePositionIsItsPentatonicBoxWithTheOtherTwoNotes() {
        // Act
        let numbered = Self.cases.filter {
            $0.position != .open && $0.scale.type.intervals.count == 7
        }

        // Assert: box N of the major or minor pentatonic on its home, every
        // note of it, or an octave up; one finger a fret; a string
        // stretching two whole steps is fingers 1, 2 and 4
        for each in numbered {
            let notes = Fretboard.notes(of: each.scale, in: each.position).inPosition
            let isMajor = [ScaleType.major, .lydian, .mixolydian].contains(each.scale.type)
            let pentatonic = Scale(
                key: each.scale.key, type: isMajor ? .majorPentatonic : .minorPentatonic)
            let box = Fretboard.notes(of: pentatonic, in: each.position).inPosition
            let places = Set(notes.map { [$0.string, $0.fret] })
            #expect(
                [0, 12].contains { raise in
                    box.allSatisfy { places.contains([$0.string, $0.fret + raise]) }
                },
                "\(each.testDescription)")
            for string in Self.strings(notes) {
                let frets = string.map(\.fret), fingers = string.compactMap(\.finger)
                #expect((frets.last ?? 0) - (frets.first ?? 0) <= 4, "\(each.testDescription)")
                if frets.count == 3, frets[2] - frets[0] == 4 {
                    #expect(fingers == [1, 2, 4], "\(each.testDescription) \(frets)")
                }
            }
        }
    }

    /// The shapes a teacher draws, low E string first: A natural minor
    /// from the fifth fret, the first finger reaching back for the G
    /// string's B; A Dorian the same with F♯ a fret above each F; C major
    /// from the seventh.
    @Test(arguments: [
        (
            "A", ScaleType.naturalMinor,
            [[5, 7, 8], [5, 7, 8], [5, 7], [4, 5, 7], [5, 6, 8], [5, 7, 8]]
        ),
        ("A", .dorian, [[5, 7, 8], [5, 7, 9], [5, 7], [4, 5, 7], [5, 7, 8], [5, 7, 8]]),
        ("A", .phrygian, [[5, 6, 8], [5, 7, 8], [5, 7, 8], [5, 7], [5, 6, 8], [5, 6, 8]]),
        ("C", .major, [[8, 10], [7, 8, 10], [7, 9, 10], [7, 9, 10], [8, 10], [7, 8, 10]]),
        ("C", .lydian, [[8, 10], [7, 9, 10], [7, 9, 10], [7, 9], [7, 8, 10], [7, 8, 10]]),
        ("G", .mixolydian, [[3, 5], [2, 3, 5], [2, 3, 5], [2, 4, 5], [3, 5, 6], [3, 5]]),
    ])
    func positionOneIsTheShapeATeacherDraws(key: String, type: ScaleType, frets: [[Int]]) throws {
        // Arrange
        let scale = Scale(key: try #require(PitchClass(name: key)), type: type)

        // Act
        let notes = Fretboard.notes(of: scale, in: .number(1)).inPosition

        // Assert
        #expect(Self.strings(notes).reversed().map { $0.map(\.fret) } == frets)
    }

    @Test func everyScaleHasFiveNumberedPositions() {
        // Act
        let numbered = ScalePosition.numbered

        // Assert
        #expect(numbered == (1...5).map(ScalePosition.number))
    }

    @Test func aScalesShapesRunUpTheNeckLeavingOutAnOpenPositionABoxPlays() {
        // Act
        let aMinor = Fretboard.shapes(of: Scale(key: PitchClass(9), type: .minorPentatonic))
        let fSharpMajor = Fretboard.shapes(of: Scale(key: PitchClass(6), type: .majorPentatonic))

        // Assert: F♯ major pentatonic's open position is its position 1
        #expect(aMinor == [.open, .number(5), .number(1), .number(2), .number(3), .number(4)])
        #expect(fSharpMajor == ScalePosition.numbered)
    }

    @Test func theOpenPositionMissesNoNoteOfItsRun() {
        // Act
        let open = Self.cases.filter { $0.position == .open }

        // Assert: from its lowest note to its highest, every note of the
        // scale is there, one finger a fret from fret 1
        for each in open {
            let notes = Fretboard.notes(of: each.scale, in: each.position).inPosition
            let pitches = Set(notes.map { Fretboard.midi(string: $0.string, fret: $0.fret) })
            let low = pitches.min() ?? 0, high = pitches.max() ?? 0
            let missing = (low...high).filter {
                each.scale.contains(PitchClass($0)) && !pitches.contains($0)
            }
            #expect(missing.isEmpty, "\(each.testDescription) misses \(missing)")
            #expect(
                notes.allSatisfy { $0.finger == nil || $0.finger == $0.fret },
                "\(each.testDescription)")
        }
    }

    @Test(arguments: 0..<12)
    func aMajorPentatonicsPositionIsTheBoxShapeOfItsRelativeMinor(key: Int) {
        // Arrange: the minor pentatonic on the major's sixth
        let major = Scale(key: PitchClass(key), type: .majorPentatonic)
        let minor = Scale(key: PitchClass(key + 9), type: .minorPentatonic)

        // Act
        let unmatched = ScalePosition.numbered.filter { position in
            guard let box = position.minorPentatonicBoxShape else { return true }
            return Fretboard.shift(from: minor, in: .number(box), to: major, in: position) == nil
        }

        // Assert: position 1 is box 2's shape, as its home is the minor's
        // second note
        #expect(unmatched.isEmpty)
        #expect(ScalePosition.number(1).minorPentatonicBoxShape == 2)
    }
}
