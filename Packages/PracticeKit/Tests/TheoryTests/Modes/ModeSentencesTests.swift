import Testing
import Theory

struct ModeSentencesTests {
    private static func scale(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    @Test func theBridgeRaisesOrLowersMajorOrMinorToTheParentsNotes() throws {
        // Act
        let mixolydian = ModeGuide.bridge(of: try Self.scale("G", .mixolydian))
        let dorian = ModeGuide.bridge(of: try Self.scale("D", .dorian))
        let locrian = ModeGuide.bridge(of: try Self.scale("B", .locrian))
        let flatHome = ModeGuide.bridge(of: try Self.scale("D♭", .mixolydian))
        let tie = ModeGuide.bridge(of: try Self.scale("G♯", .dorian))

        // Assert
        #expect(
            mixolydian
                == "G Mixolydian is G major with F♯ lowered to F: the notes of C major, with G as home."
        )
        #expect(
            dorian
                == "D Dorian is D minor with B♭ raised to B: the notes of C major, with D as home.")
        #expect(
            locrian
                == "B Locrian is B minor with C♯ lowered to C and F♯ lowered to F: the notes of C major, with B as home."
        )
        #expect(
            flatHome
                == "D♭ Mixolydian is D♭ major with C lowered to C♭ (played as B): the notes of G♭ major, with D♭ as home."
        )
        #expect(
            tie
                == "G♯ Dorian is G♯ minor with E raised to E♯ (played as F): the notes of F♯ major, with G♯ as home."
        )
    }

    @Test(arguments: Mode.allCases)
    func everyBridgeGoesTheWayTheModeChanges(mode: Mode) {
        // Act
        let bridges = (0..<12).map {
            ModeGuide.bridge(of: ModalScale(home: PitchClass($0), mode: mode))
        }

        // Assert: Lydian and Dorian raise a note; Mixolydian, Phrygian and
        // Locrian lower; major and minor need no bridge
        let raised = [Mode.lydian, .dorian].contains(mode)
        for bridge in bridges {
            if mode.isYardstick {
                #expect(bridge == nil)
            } else {
                #expect(
                    bridge?.contains(raised ? " raised to " : " lowered to ") == true,
                    "\(bridge ?? "")")
                #expect(
                    bridge?.contains(raised ? " lowered to " : " raised to ") == false,
                    "\(bridge ?? "")")
            }
        }
    }

    @Test func aBlackKeyHomeSaysWhyItIsWrittenAsItIs() throws {
        // Act
        let fewer = ModeGuide.respelling(of: try Self.scale("C♯", .dorian))
        let tie = ModeGuide.respelling(of: try Self.scale("D♭", .mixolydian))
        let double = ModeGuide.respelling(of: try Self.scale("E♭", .lydian))
        let whiteKey = ModeGuide.respelling(of: try Self.scale("B", .lydian))
        let whiteKeyWrittenFlat = ModeGuide.respelling(
            of: try #require(Key(named: "G♭")).mode(.lydian))

        // Assert: "fewer" only when it is
        #expect(fewer == "Written C♯, not D♭: C♯ Dorian has 5 sharps, D♭ Dorian 7 flats.")
        #expect(tie == "Also written C♯ Mixolydian, with 6 sharps instead of 6 flats.")
        #expect(double == "Written E♭, not D♯: D♯ Lydian would need a double sharp.")
        #expect(whiteKey == nil)
        #expect(whiteKeyWrittenFlat == "Also written B Lydian, with 6 sharps instead of 6 flats.")
    }

    @Test func inBriefAModeIsItsMajorOrMinorWithTheNotesItChanges() throws {
        // Act
        let mixolydian = ModeGuide.brief(of: try Self.scale("G", .mixolydian))
        let dorian = ModeGuide.brief(of: try Self.scale("G", .dorian))
        let flatHome = ModeGuide.brief(of: try Self.scale("D♭", .mixolydian))
        let tie = ModeGuide.brief(of: try Self.scale("G♯", .dorian))
        let major = ModeGuide.brief(of: try Self.scale("G", .ionian))
        let minor = ModeGuide.brief(of: try Self.scale("G", .aeolian))

        // Assert: major and minor are the yardsticks themselves
        #expect(mixolydian == "G major with F, not F♯.")
        #expect(dorian == "G minor with E, not E♭.")
        #expect(flatHome == "D♭ major with C♭ (played as B), not C.")
        #expect(tie == "G♯ minor with E♯ (played as F), not E.")
        #expect(major == "The everyday bright scale.")
        #expect(minor == "The everyday dark scale.")
    }

    @Test func aModeSpelledApartFromItsMajorOrMinorSaysWhichKeyThatIs() throws {
        // Arrange: E♭ Phrygian is written in sharps, as D♯, while E♭
        // minor keeps its flats
        let phrygian = try Self.scale("E♭", .phrygian)

        // Act
        let brief = ModeGuide.brief(of: phrygian)
        let bridge = ModeGuide.bridge(of: phrygian)

        // Assert
        #expect(brief == "D♯ minor (the same as E♭ minor) with E, not E♯ (played as F).")
        #expect(bridge?.hasPrefix("D♯ Phrygian is D♯ minor (the same as E♭ minor) with ") == true)
    }

    @Test func aWhiteKeyWrittenWithASharpOrFlatSaysTheNoteToPlay() throws {
        // Arrange: G♭ Lydian and G♯ Dorian, and G♭ Ionian as G♭ major
        // writes it
        let lydian = try Self.scale("G♭", .lydian)
        let dorian = try Self.scale("G♯", .dorian)
        let ionian = try #require(Key(named: "G♭")).mode(.ionian)

        // Act
        let flat = ModeGuide.brief(of: lydian)
        let sharp = ModeGuide.brief(of: dorian)
        let bridge = ModeGuide.bridge(of: dorian)
        let step = ModeGuide.darkerStep(of: ionian)

        // Assert
        #expect(flat == "G♭ major (the same as F♯ major) with C, not C♭ (played as B).")
        #expect(sharp == "G♯ minor with E♯ (played as F), not E.")
        #expect(
            bridge?.hasPrefix("G♯ Dorian is G♯ minor with E raised to E♯ (played as F):") == true)
        #expect(step == "One step darker than G♭ Lydian: C becomes C♭ (played as B).")
    }

    @Test func noModeIsDescribedWithADoubleSharpOrFlat() {
        // Arrange: every mode as it is written alone, and as each key with a
        // signature writes its seven, which the circle and Keys show
        let alone = (0..<12).flatMap { home in
            Mode.allCases.map { ModalScale(home: PitchClass(home), mode: $0) }
        }
        let scales = alone + Key.all.flatMap(\.modes)

        // Act
        let doubled = scales.filter { scale in
            let words = [
                ModeGuide.bridge(of: scale), ModeGuide.brief(of: scale),
                ModeGuide.darkerStep(of: scale), ModeGuide.giveaway(of: scale),
                ModeGuide.respelling(of: scale),
            ]
            return words.compactMap(\.self).joined().contains { "𝄪𝄫".contains($0) }
        }

        // Assert
        #expect(doubled.map(\.name) == [])
    }
}
