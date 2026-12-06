import Testing
import Theory

struct ScaleTests {
    @Test func aMinorPentatonicHasItsFiveNotes() throws {
        // Act
        let scale = Scale(key: try #require(PitchClass(name: "A")), type: .minorPentatonic)

        // Assert
        #expect(scale.pitchClasses.map { $0.name() } == ["A", "C", "D", "E", "G"])
        #expect(scale.name == "A minor pentatonic")
    }

    @Test func flatKeysAreSpelledWithFlats() throws {
        // Act & Assert
        #expect(Scale(key: PitchClass(10), type: .major).name == "B♭ major")
        #expect(Scale(key: PitchClass(10), type: .blues).name == "B♭ blues")
        #expect(Scale(key: PitchClass(6), type: .minorPentatonic).name == "F♯ minor pentatonic")
    }

    @Test(arguments: [
        ("E♯", 5), ("B♯", 0), ("C♭", 11), ("F♭", 4), ("F𝄪", 7), ("B𝄫", 9), ("Bb", 10),
        ("C#", 1),
    ])
    func everySpellingOfANoteIsRead(name: String, value: Int) throws {
        // Act
        let pitch = try #require(PitchClass(name: name))

        // Assert
        #expect(pitch.value == value)
    }

    @Test(arguments: ["H", "", "Cx", "c"])
    func whatIsNotANoteIsRefused(name: String) {
        // Act & Assert
        #expect(PitchClass(name: name) == nil)
    }

    @Test(arguments: [
        (1, ScaleType.naturalMinor, "C♯ natural minor"),
        (8, .minorPentatonic, "G♯ minor pentatonic"),
        (6, .major, "F♯ major"),
        (1, .major, "D♭ major"),
        (3, .blues, "E♭ blues"),
        (10, .naturalMinor, "B♭ natural minor"),
    ])
    func scalesAreNamedAsTheKeysAreWritten(root: Int, type: ScaleType, name: String) {
        // Act & Assert
        #expect(Scale(key: PitchClass(root), type: type).name == name)
    }

    @Test func pitchClassesWrapAroundTheOctave() throws {
        // Act & Assert
        #expect(PitchClass(-1) == PitchClass(name: "B"))
        #expect(PitchClass(14) == PitchClass(name: "D"))
        #expect(PitchClass(name: "Bb") == PitchClass(name: "A#"))
        #expect(PitchClass(name: "H") == nil)
    }
}

struct FretboardTests {
    @Test func aMinorPentatonicPositionOneIsTheFamiliarBoxAtFiveToEight() throws {
        // Act
        let notes = Fretboard.notes(
            of: Scale(key: try #require(PitchClass(name: "A")), type: .minorPentatonic),
            in: .number(1)
        )
        .inPosition

        // Assert: two notes on every string, frets 5 to 8
        #expect(notes.count == 12)
        #expect(Set(notes.map(\.fret)) == [5, 7, 8])
        #expect(notes.filter { $0.string == 6 }.map(\.fret) == [5, 8])
        #expect(notes.filter { $0.string == 2 }.map(\.fret) == [5, 8])
        #expect(notes.filter(\.isRoot).map(\.string).sorted() == [1, 4, 6])
        #expect(notes.first { $0.fret == 8 }?.finger == 4)
    }

    @Test func positionTwoStartsOnTheNextNote() throws {
        // Act
        let notes = Fretboard.notes(
            of: Scale(key: try #require(PitchClass(name: "A")), type: .minorPentatonic),
            in: .number(2)
        )
        .inPosition

        // Assert: from C on the low E string
        #expect(notes.filter { $0.string == 6 }.map(\.fret) == [8, 10])
    }

    @Test func aSevenNoteScalePlaysThreeNotesPerString() throws {
        // Act
        let notes = Fretboard.notes(
            of: Scale(key: try #require(PitchClass(name: "G")), type: .major), in: .number(1)
        ).inPosition

        // Assert
        #expect(notes.count == 18)
        #expect(notes.filter { $0.string == 6 }.map(\.fret) == [3, 5, 7])
    }

    @Test func aSevenNoteScaleIsFingeredStringByString() throws {
        // Act
        let notes = Fretboard.notes(
            of: Scale(key: try #require(PitchClass(name: "G")), type: .major), in: .number(1)
        ).inPosition

        // Assert: each string starts on the index; whole-whole and
        // half-whole are 1-2-4, whole-half is 1-3-4
        let fingers = (1...6).map { string in
            notes.filter { $0.string == string }.sorted { $0.fret < $1.fret }.map(\.finger)
        }
        #expect(fingers[5] == [1, 2, 4])  // low E: G A B, frets 3 5 7
        #expect(fingers[3] == [1, 2, 4])  // D: F♯ G A, frets 4 5 7
        #expect(fingers[1] == [1, 3, 4])  // B: E F♯ G, frets 5 7 8
        #expect(fingers[0] == [1, 3, 4])  // high E: A B C, frets 5 7 8
    }

    @Test func noStringAsksOneFingerForTwoFrets() throws {
        // Act
        let all = (0..<12).flatMap { key in
            ScaleType.allCases.flatMap { type in
                (1...5).map {
                    Fretboard.notes(of: Scale(key: PitchClass(key), type: type), in: .number($0))
                }
            }
        }

        // Assert: on every string, fingers rise with the frets, one finger a fret
        let strings = all.flatMap { position in
            (1...6).map { string in
                position.inPosition.filter { $0.string == string && $0.finger != nil }
                    .sorted { $0.fret < $1.fret }.compactMap(\.finger)
            }
        }
        #expect(strings.allSatisfy { zip($0, $0.dropFirst()).allSatisfy { $0 < $1 } })
    }

    @Test func theBluesAddsTheFlatFifthToTheBox() throws {
        // Act
        let blues = Fretboard.notes(
            of: Scale(key: try #require(PitchClass(name: "A")), type: .blues), in: .number(1)
        ).inPosition

        // Assert: E flat on the A string (fret 6) and the G string (fret 8)
        #expect(blues.count > 12)
        #expect(blues.contains { $0.string == 5 && $0.fret == 6 })
    }

    @Test func theOpenPositionUsesOpenStrings() throws {
        // Act
        let notes = Fretboard.notes(
            of: Scale(key: try #require(PitchClass(name: "E")), type: .minorPentatonic), in: .open
        )
        .inPosition

        // Assert
        #expect(notes.allSatisfy { $0.fret <= 3 })
        #expect(notes.filter { $0.fret == 0 }.count == 6)
        #expect(notes.filter { $0.fret == 0 }.allSatisfy { $0.finger == nil })
    }

    @Test func theOpenPositionIsOneFingerAFretFromFretOne() throws {
        // Act: D major has no note on fret 1 of any string
        let notes = Fretboard.notes(
            of: Scale(key: try #require(PitchClass(name: "D")), type: .major), in: .open
        ).inPosition

        // Assert: index on 1, middle on 2, ring on 3, little on 4
        #expect(notes.filter { $0.fret > 0 }.allSatisfy { $0.finger == $0.fret })
    }

    @Test func aSevenNoteOpenPositionReachesFretFour() throws {
        // Act
        let notes = Fretboard.notes(
            of: Scale(key: try #require(PitchClass(name: "G")), type: .major), in: .open
        ).inPosition

        // Assert: F♯ on the D string, fret 4, under the little finger; the
        // G string's fret 4 is the open B's note, played open
        #expect(notes.contains { $0.string == 4 && $0.fret == 4 && $0.finger == 4 })
        #expect(!notes.contains { $0.string == 3 && $0.fret == 4 })
    }

    @Test func everyPositionOfEveryKeyIsPlayable() throws {
        // Act
        let all = (0..<12).flatMap { key in
            ScaleType.allCases.flatMap { type in
                (1...5).map {
                    Fretboard.notes(of: Scale(key: PitchClass(key), type: type), in: .number($0))
                }
            }
        }

        // Assert: playable on any neck of 19 frets or more, starting by fret 12
        #expect(all.allSatisfy { $0.inPosition.allSatisfy { (0...19).contains($0.fret) } })
        #expect(all.allSatisfy { ($0.inPosition.map(\.fret).min() ?? 0) <= 12 })
    }

    @Test func theRestOfTheScaleIsShownOutsideThePosition() throws {
        // Act
        let (inPosition, outside) = Fretboard.notes(
            of: Scale(key: try #require(PitchClass(name: "A")), type: .minorPentatonic),
            in: .number(1))

        // Assert
        #expect(!outside.isEmpty)
        #expect(Set(outside).isDisjoint(with: Set(inPosition)))
        #expect(outside.allSatisfy { $0.finger == nil })
    }
}
