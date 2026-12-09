import Testing
import Theory

struct ModePanelTests {
    private static func scale(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    @Test func theLadderNamesTheNoteEachStepLowers() {
        // Act
        let labels = Mode.allCases.map(ModeGuide.ladderLabel)

        // Assert: each by the note lowered alone, as its feel names major
        // and minor
        #expect(labels == ["brightest", "♮4", "♭7", "♭3", "♭6", "♭2", "♭5"])
    }

    @Test func eachStepDarkerSaysWhichNoteFell() throws {
        // Act & Assert
        #expect(
            ModeGuide.darkerStep(of: try Self.scale("G", .mixolydian))
                == "One step darker than G Ionian: F♯ becomes F.")
        #expect(
            ModeGuide.darkerStep(of: try Self.scale("F", .lydian))
                == "The brightest of the seven: each step darker lowers one note.")
    }

    @Test func aStepThatRewritesHomeSaysSo() throws {
        // Arrange: a black-key home whose next step darker is written the
        // other way (F♯ Ionian, then G♭ Mixolydian)
        let all = (0..<12).flatMap { home in
            Mode.allCases.map { ModalScale(home: PitchClass(home), mode: $0) }
        }
        let darker = try #require(all.first { $0.darkerStep?.rewritesHome == true })

        // Act
        let words = ModeGuide.darkerStep(of: darker)

        // Assert
        #expect(
            words.hasSuffix("Same home note, written \(darker.notes[0]) from here."), "\(words)")
    }

    @Test func theGiveawayChordHoldsOnlyTheNotesItHolds() throws {
        // Act
        let mixolydian = ModeGuide.giveaway(of: try Self.scale("G", .mixolydian))
        let locrian = ModeGuide.giveaway(of: try Self.scale("B", .locrian))

        // Assert: Locrian's C chord holds its C, not its F
        #expect(
            mixolydian
                == "The diamond marks the F chord: the backing plays it against home because it holds F, the note that makes the mode."
        )
        #expect(
            locrian
                == "The diamond marks the C chord: the backing plays it against home because it holds C, one of the notes that make the mode."
        )
    }

    @Test func majorAndMinorAreTheYardsticks() throws {
        // Act & Assert
        #expect(
            ModeGuide.giveaway(of: try Self.scale("C", .ionian))
                == "The major scale: the yardstick the other modes are heard against.")
        #expect(
            ModeGuide.giveaway(of: try Self.scale("A", .aeolian))
                == "The natural minor scale: the yardstick the other modes are heard against.")
    }

    @Test func aKeysFamilyRunsClockwiseRoundTheCircle() throws {
        // Act
        let family = Key(try #require(PitchClass(name: "C"))).modes

        // Assert: F C G D A E B, brightest to darkest, all C major's notes
        #expect(
            family.map(\.name) == [
                "F Lydian", "C Ionian", "G Mixolydian", "D Dorian", "A Aeolian", "E Phrygian",
                "B Locrian",
            ])
        #expect(family.allSatisfy { $0.parent.tonic.value == 0 })
    }

    @Test(arguments: [
        (
            "F♯",
            [
                "B Lydian", "F♯ Ionian", "C♯ Mixolydian", "G♯ Dorian", "D♯ Aeolian",
                "A♯ Phrygian", "E♯ Locrian",
            ]
        ),
        (
            "G♭",
            [
                "C♭ Lydian", "G♭ Ionian", "D♭ Mixolydian", "A♭ Dorian", "E♭ Aeolian",
                "B♭ Phrygian", "F Locrian",
            ]
        ),
    ])
    func aFamilyIsSpelledAsItsKeyIs(key: String, names: [String]) throws {
        // Arrange
        let parent = try #require(Key(named: key))

        // Act
        let family = parent.modes

        // Assert
        #expect(family.map(\.name) == names)
    }

    @Test func aModesFamilyIncludesItSpelledTheSameWay() throws {
        // Arrange: D♭ Mixolydian, whose notes are G♭ major's
        let modal = try Self.scale("D♭", .mixolydian)

        // Act
        let family = modal.parent.modes

        // Assert
        #expect(family.contains { $0.name == modal.name })
    }

    @Test(arguments: [
        ("G", Mode.ionian, "G Ionian"), ("G", .lydian, "C Lydian"), ("F♯", .ionian, "F♯ Ionian"),
        ("G♭", .lydian, "C♭ Lydian"),
    ])
    func aKeysModeIsSpelledAsTheKeyIs(key: String, mode: Mode, name: String) throws {
        // Arrange
        let key = try #require(Key(named: key))

        // Act & Assert
        #expect(key.mode(mode).name == name)
    }

    @Test(arguments: [
        ("F♯", Mode.lydian, "F♯ Lydian"), ("C", .dorian, "A Dorian"), ("F", .ionian, "C Ionian"),
    ])
    func theSameModeAFifthUpIsSpelledByLetter(key: String, mode: Mode, fifthUp: String) throws {
        // Arrange: B Lydian, D Dorian, F Ionian
        let modal = try #require(Key(named: key)).mode(mode)

        // Act & Assert: F♯ Lydian a fifth above B, not G♭ Lydian
        #expect(modal.fifthUp.name == fifthUp)
    }
}
