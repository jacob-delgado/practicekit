import Testing
import Theory

struct ModePanelTests {
    private static func scale(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    @Test func theLadderNamesTheNotesThatMakeEachMode() {
        // Arrange
        let onG = Mode.allCases.map { ModalScale(home: PitchClass(7), mode: $0) }

        // Act
        let labels = onG.map(ModeGuide.ladderLabel)

        // Assert: each by what sets it apart from major or minor on G, as
        // its lesson and the diamond name it; Dorian's 6th in words, as a
        // natural sign beside a sharp note (F♯ Dorian's D♯) reads as a
        // contradiction
        #expect(
            labels == [
                "C♯ (♯4)", "no change", "F (♭7)", "E (raised\u{A0}6th)", "no change", "A♭ (♭2)",
                "A♭ D♭ (♭2\u{A0}♭5)",
            ])
    }

    @Test(arguments: 0..<12)
    func aRungNeverBreaksInsideItsParentheses(home: Int) {
        // Arrange
        let rungs = Mode.allCases.map { ModalScale(home: PitchClass(home), mode: $0) }

        // Act
        let inParentheses = rungs.map(ModeGuide.ladderLabel).compactMap { label in
            label.firstIndex(of: "(").flatMap { open in
                label[open...].firstIndex(of: ")").map { label[open...$0] }
            }
        }

        // Assert: one unbroken piece, joined by non-breaking spaces
        #expect(inParentheses.count == 5)
        #expect(!inParentheses.contains { $0.contains(" ") })
    }

    /// A rung's help tag names the row's keys as they work: Space starts
    /// the backing chords with nothing sounding and stops any sound.
    @Test func aRungsHelpTagNamesTheRowsKeys() throws {
        // Arrange
        let dorian = try Self.scale("G", .dorian)

        // Act
        let help = ModeGuide.rungHelp(dorian)

        // Assert
        #expect(
            help
                == "Show G Dorian; ← and → step brighter or darker, and Space starts the backing chords or stops what’s playing"
        )
    }

    /// A chord tile's help tag says it plays, and where its name has no
    /// fret of its own, where it's played, as the tile has no room to.
    @Test func aChordTilesHelpTagSaysItPlays() throws {
        // Arrange
        let mixolydian = try Self.scale("G", .mixolydian)
        let cFlat = try #require(Key(named: "C♭")).mode(.ionian)

        // Act
        let flatSeven = mixolydian.chords()[6].help
        let home = cFlat.chords()[0].help

        // Assert
        #expect(flatSeven == "Hear F")
        #expect(home == "Hear C♭ (played as B)")
    }

    @Test(arguments: [
        (Mode.dorian, "G Dorian, warmer minor: E (raised 6th)"),
        (.mixolydian, "G Mixolydian, bluesy major: F (flat 7)"),
        (.ionian, "G Ionian, major: no change"),
        (.locrian, "G Locrian, unstable: A flat D flat (flat 2 flat 5)"),
    ])
    func aRungIsSpokenAsItReads(mode: Mode, spoken: String) {
        // Arrange
        let rung = ModalScale(home: PitchClass(7), mode: mode)

        // Act & Assert: its name, feel and label, not the step to it
        #expect(ModeGuide.spokenRung(rung) == spoken)
    }

    /// The circle's rule worked on the home shown: one sharp fewer or one
    /// flat more each step darker, each count with its kind, as a bare
    /// "Phrygian 3" read as a position; where home is written anew, the
    /// rule's own count beside it, as 5 sharps seemed to break it.
    @Test(arguments: [
        (
            "G",
            "On G, darker step by step: G Lydian has 2 sharps, G Ionian 1 sharp, G Mixolydian none, G Dorian 1 flat, G Aeolian 2 flats, G Phrygian 3 flats and G Locrian 4 flats."
        ),
        (
            "D♭",
            "On D♭, darker step by step: D♭ Lydian has 4 flats, D♭ Ionian 5 flats, D♭ Mixolydian 6 flats, C♯ Dorian 5 sharps (as D♭ Dorian, 7 flats), C♯ Aeolian 4 sharps, C♯ Phrygian 3 sharps and C♯ Locrian 2 sharps."
        ),
    ])
    func theRowIsWorkedOnItsHomeByEachModesSharpsOrFlats(home: String, worked: String) throws {
        // Arrange
        let shown = ModalScale(home: try #require(PitchClass(name: home)), mode: .ionian)

        // Act
        let line = ModeGuide.signaturesAlongTheRow(from: shown)

        // Assert
        #expect(line == worked)
    }

    @Test(arguments: [
        ("D♭", Mode.ionian, "Home: D♭, written C♯ from Dorian to Locrian."),
        ("G", .ionian, "Home: G."),
    ])
    func theLadderSaysWhereItWritesHomeTheOtherWay(
        home: String, mode: Mode, heading: String
    ) throws {
        // Arrange: D♭ Dorian would need C♭ major's seven flats, so it and
        // the modes darker are written from C♯, with their notes
        let shown = try Self.scale(home, mode)

        // Act & Assert
        #expect(ModeGuide.ladderHome(of: shown) == heading)
    }

    @Test func aLadderWrittenTheOtherWayAllButShownSaysTheOtherSix() throws {
        // Arrange: C♭ major's Ionian, every other mode on that home written B
        let shown = try #require(Key(named: "C♭")).mode(.ionian)

        // Act & Assert
        #expect(
            ModeGuide.ladderHome(of: shown) == "Home: C♭ (played as B), written B in the other six."
        )
    }

    @Test(arguments: [("G♭", "D♭"), ("C♯", "G♯")])
    func theShownRungIsWrittenAsTheShownMode(key: String, fifth: String) throws {
        // Arrange: a key's own Ionian, written as the key is, not as
        // F♯ or D♭ Ionian would be
        let shown = try #require(Key(named: key)).mode(.ionian)

        // Act
        let rung = ModeGuide.ladder(from: shown)[Mode.ionian.brightness]

        // Assert
        #expect(rung == shown)
        #expect(rung.notes[4] == fifth)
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
        // Arrange: G♭ Lydian, then F♯ Ionian and every darker mode on F♯
        let darker = try Self.scale("F♯", .ionian)

        // Act
        let words = ModeGuide.darkerStep(of: darker)

        // Assert
        #expect(
            words
                == "One step darker than G♭ Lydian: C becomes B. Same home note, written F♯ from here."
        )
    }

    @Test func aStepRewritingHomeForOneRungSaysHereNotFromHere() throws {
        // Arrange: C♯ major's Ionian, between D♭ Lydian and D♭ Mixolydian,
        // as C♯ Lydian and Mixolydian would need more sharps
        let shown = try #require(Key(named: "C♯")).mode(.ionian)

        // Act
        let steps = ModeGuide.ladderSteps(from: shown)

        // Assert: each step from the rung beside it, as the row shows them
        #expect(
            steps[Mode.ionian.brightness]
                == "One step darker than D♭ Lydian: G becomes F♯. Same home note, written C♯ here.")
        #expect(
            steps[Mode.mixolydian.brightness]
                == "One step darker than C♯ Ionian: B♯ (played as C) becomes C♭ (played as B). Same home note, written D♭ here."
        )
        #expect(ModeGuide.darkerStep(of: shown) == steps[Mode.ionian.brightness])
    }

    @Test func theGiveawayChordHoldsOnlyTheNotesItHolds() throws {
        // Act
        let mixolydian = ModeGuide.giveaway(of: try Self.scale("G", .mixolydian))
        let locrian = ModeGuide.giveaway(of: try Self.scale("B", .locrian))

        // Assert: Locrian's home chord holds its F, not its C, as its Which
        // Mode card says: the ♭II beside it is Phrygian's too
        #expect(
            mixolydian
                == "The diamond marks the F chord: the backing plays it against home because it holds F, the note that makes the mode."
        )
        #expect(
            locrian
                == "The diamond marks home, Bdim: F, the ♭5, makes the home chord diminished, and no other mode’s home chord is."
        )
    }

    /// With Sevenths on, the sentence names the chord the row shows.
    @Test func theGiveawayNamesTheSeventhChordTheRowShows() throws {
        // Act
        let mixolydian = ModeGuide.giveaway(of: try Self.scale("G", .mixolydian), sevenths: true)
        let locrian = ModeGuide.giveaway(of: try Self.scale("B", .locrian), sevenths: true)

        // Assert
        #expect(
            mixolydian
                == "The diamond marks the F chord (Fmaj7): the backing plays it against home because it holds F, the note that makes the mode."
        )
        #expect(
            locrian
                == "The diamond marks home, Bm7♭5: F, the ♭5, makes the home chord half-diminished, and no other mode’s home chord is."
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
        // Arrange: F♯ major's Locrian is E♯ Locrian, spelled as the key is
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
