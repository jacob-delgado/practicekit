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
            ([ScalePosition.open] + (1...7).map(ScalePosition.number)).map {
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

    @Test func aBoxThatWouldReachTheNutIsPlayedAnOctaveUp() throws {
        // Arrange
        let aMinor = Scale(key: try #require(PitchClass(name: "A")), type: .minorPentatonic)

        // Act
        let frets = Fretboard.frets(of: aMinor, in: .number(4))

        // Assert: box 4 from the E at fret 12, not from the open E
        #expect(frets == 12...15)
    }

    @Test func aNumberedPositionIsAnUnbrokenRunUpTheScale() {
        // Act
        let numbered = Self.cases.filter { $0.position != .open && $0.scale.type != .blues }

        // Assert: three notes a string for seven-note scales, two for a
        // pentatonic, each the next note of the scale from the one before
        for each in numbered {
            let notes = Fretboard.notes(of: each.scale, in: each.position).inPosition
            let perString = each.scale.type.intervals.count == 7 ? 3 : 2
            let strings = Self.strings(notes)
            #expect(strings.allSatisfy { $0.count == perString }, "\(each.testDescription)")
            let run = strings.reversed().flatMap { $0 }.map {
                Fretboard.midi(string: $0.string, fret: $0.fret)
            }
            let steps = zip(run, run.dropFirst()).map { next in
                (1...4).first { each.scale.contains(PitchClass(next.0 + $0)) } == next.1 - next.0
            }
            #expect(steps.allSatisfy { $0 }, "\(each.testDescription) \(run)")
        }
    }

    @Test func aSevenNoteStringIsFingeredOneTwoFourOrOneThreeFour() {
        // Act
        let numbered = Self.cases.filter {
            $0.position != .open && $0.scale.type.intervals.count == 7
        }

        // Assert: span at most four frets; half-whole and whole-whole are
        // 1-2-4, whole-half 1-3-4; a string from an open note counts from fret 1
        for each in numbered {
            for string in Self.strings(
                Fretboard.notes(of: each.scale, in: each.position).inPosition)
            {
                let frets = string.map(\.fret), fingers = string.map(\.finger)
                #expect(frets[2] - frets[0] <= 4, "\(each.testDescription) \(frets)")
                guard frets[0] > 0 else {
                    #expect(
                        fingers == frets.map { $0 == 0 ? nil : $0 },
                        "\(each.testDescription) \(frets)")
                    continue
                }
                let middle = frets[1] - frets[0] == 1 ? 2 : frets[2] - frets[1] == 1 ? 3 : 2
                #expect(fingers == [1, middle, 4], "\(each.testDescription) \(frets) → \(fingers)")
            }
        }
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
}
