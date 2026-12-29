import Testing
import Theory

struct ModalScaleTests {
    private static let everyHome = (0..<12).map { PitchClass($0) }

    @Test func gMixolydianIsGMajorWithFForFSharp() throws {
        // Act
        let scale = ModalScale(home: try #require(PitchClass(name: "G")), mode: .mixolydian)

        // Assert
        #expect(scale.notes == ["G", "A", "B", "C", "D", "E", "F"])
        #expect(scale.changes == [ModalScale.Change(degree: "♭7", note: "F", instead: "F♯")])
        #expect(scale.parent.tonicName == "C")
        #expect(scale.name == "G Mixolydian")
    }

    @Test(arguments: [
        (home: "G", mode: Mode.ionian, semitones: 2, heard: "A Ionian"),
        (home: "E", mode: Mode.aeolian, semitones: -2, heard: "D Aeolian"),
        (home: "G", mode: Mode.ionian, semitones: 1, heard: "A♭ Ionian"),
        (home: "C", mode: Mode.dorian, semitones: -1, heard: "B Dorian"),
    ])
    func aShiftedSongIsInTheKeyItsNotesAreHeardIn(
        home: String, mode: Mode, semitones: Int, heard: String
    ) throws {
        // Arrange
        let scale = ModalScale(home: try #require(PitchClass(name: home)), mode: mode)

        // Act
        let shifted = scale.shifted(by: KeyShift(semitones: semitones))

        // Assert
        #expect(shifted.name == heard)
    }

    @Test(arguments: Mode.allCases)
    func everyHomeIsSevenLettersWithItsParentsNotes(mode: Mode) {
        // Act
        let scales = Self.everyHome.map { ModalScale(home: $0, mode: mode) }

        // Assert: one of each letter, no double sharps or flats, no sharps
        // beside flats, and exactly the notes of the major key it names
        for scale in scales {
            #expect(Set(scale.notes.map { $0.prefix(1) }).count == 7, "\(scale.name)")
            #expect(!scale.notes.contains { $0.contains("𝄪") || $0.contains("𝄫") }, "\(scale.name)")
            #expect(
                !(scale.notes.contains { $0.contains("♯") }
                    && scale.notes.contains { $0.contains("♭") }))
            #expect(Set(scale.notes) == Set(scale.parent.spelledScale), "\(scale.name)")
        }
    }

    @Test(arguments: [
        (6, Mode.lydian, "G♭ Lydian"), (1, Mode.dorian, "C♯ Dorian"), (6, Mode.ionian, "F♯ Ionian"),
        (8, Mode.aeolian, "G♯ Aeolian"), (1, Mode.mixolydian, "D♭ Mixolydian"),
    ])
    func homeIsWrittenWithTheFewerSharpsAndFlats(home: Int, mode: Mode, name: String) {
        // Act
        let scale = ModalScale(home: PitchClass(home), mode: mode)

        // Assert
        #expect(scale.name == name)
    }

    @Test(arguments: [
        (8, Mode.dorian, "G♯ Dorian"), (10, Mode.phrygian, "B♭ Phrygian"),
        (3, Mode.aeolian, "E♭ Aeolian"), (1, Mode.mixolydian, "D♭ Mixolydian"),
    ])
    func aTieIsWrittenAsTheModesOwnMajorOrMinorKey(home: Int, mode: Mode, name: String) {
        // Act
        let scale = ModalScale(home: PitchClass(home), mode: mode)

        // Assert: the dark modes as the minor keys are written (G♯, not A♭,
        // minor), the bright ones as the major keys
        #expect(scale.name == name)
    }

    @Test func dorianNamesItsNaturalSixth() throws {
        // Act
        let scale = ModalScale(home: try #require(PitchClass(name: "D")), mode: .dorian)

        // Assert
        #expect(scale.changes == [ModalScale.Change(degree: "♮6", note: "B", instead: "B♭")])
        #expect(scale.degrees == ["1", "2", "♭3", "4", "5", "6", "♭7"])
    }

    @Test func ionianAndAeolianAreTheYardsticks() {
        // Act
        let yardsticks = Self.everyHome.flatMap {
            [ModalScale(home: $0, mode: .ionian), ModalScale(home: $0, mode: .aeolian)]
        }

        // Assert
        #expect(yardsticks.allSatisfy { $0.changes.isEmpty })
    }

    @Test(arguments: Mode.allCases.filter { $0 != .lydian })
    func eachDarkerModeLowersOneNoteAHalfStep(mode: Mode) {
        // Act
        let pairs = Self.everyHome.map { home in
            let darker = ModalScale(home: home, mode: mode)
            return (darker, ModalScale(home: home, mode: Mode.allCases[mode.brightness - 1]))
        }

        // Assert: one pitch differs, a half step lower, from the brighter
        // mode on home as it is written alone
        for (darker, brighter) in pairs {
            let lowered = zip(darker.pitches, brighter.pitches).filter { $0 != $1 }
            #expect(lowered.count == 1, "\(darker.name)")
            #expect(lowered.allSatisfy { PitchClass($1.value - 1) == $0 }, "\(darker.name)")
            #expect(darker.darkerStep?.brighter == brighter.name, "\(darker.name)")
        }
    }

    @Test func aStepDarkerIsFromTheBrighterModeOnHomeAsItIsWritten() throws {
        // Arrange: G♭ Ionian, as G♭ major writes it
        let ionian = try #require(Key(named: "G♭")).mode(.ionian)

        // Act
        let step = ionian.darkerStep

        // Assert: from G♭ Lydian, never F♯ Lydian's B♯
        #expect(
            step
                == ModalScale.DarkerStep(
                    brighter: "G♭ Lydian", from: "C", to: "C♭", degree: "4", rewritesHome: false))
    }

    @Test func aStepThatRewritesHomeSaysSo() {
        // Act: F♯ Ionian, as F♯ major is written, one step darker than G♭
        // Lydian, whose five flats beat F♯ Lydian's seven sharps
        let step = ModalScale(home: PitchClass(6), mode: .ionian).darkerStep

        // Assert
        #expect(
            step
                == ModalScale.DarkerStep(
                    brighter: "G♭ Lydian", from: "C", to: "B", degree: "4", rewritesHome: true))
    }

    @Test func chordsCarryNumeralsAndNames() throws {
        // Act
        let scale = ModalScale(home: try #require(PitchClass(name: "G")), mode: .mixolydian)

        // Assert
        #expect(
            scale.chords().map { "\($0.numeral) \($0.name)" } == [
                "I G", "ii Am", "iii° Bdim", "IV C", "v Dm", "vi Em", "♭VII F",
            ])
        #expect(
            scale.chords(sevenths: true).map { "\($0.numeral) \($0.name)" } == [
                "I7 G7", "ii7 Am7", "iiiø7 Bm7♭5", "IVmaj7 Cmaj7", "v7 Dm7", "vi7 Em7",
                "♭VIImaj7 Fmaj7",
            ])
    }

    @Test func lydianAndPhrygianNumeralsCarryTheirSharpAndFlat() throws {
        // Act
        let lydian = ModalScale(home: try #require(PitchClass(name: "F")), mode: .lydian)
        let phrygian = ModalScale(home: try #require(PitchClass(name: "E")), mode: .phrygian)

        // Assert
        #expect(lydian.chords().map(\.numeral) == ["I", "II", "iii", "♯iv°", "V", "vi", "vii"])
        #expect(
            phrygian.chords().map(\.numeral) == ["i", "♭II", "♭III", "iv", "v°", "♭VI", "♭vii"])
    }

    @Test(arguments: 0..<12)
    func aPentatonicIsNamedAsItsModeWritesHome(home: Int) {
        // Act
        let named = Mode.allCases.map { ModalScale(home: PitchClass(home), mode: $0) }
            .compactMap { scale in scale.fromPentatonic.map { (scale.notes[0], $0.name) } }

        // Assert
        #expect(!named.isEmpty)
        for (written, name) in named { #expect(name.hasPrefix(written + " "), "\(name)") }
    }

    @Test func aModeIsAPentatonicYouKnowPlusTwoNotes() throws {
        // Act
        let dorian = ModalScale(home: try #require(PitchClass(name: "A")), mode: .dorian)
            .fromPentatonic
        let mixolydian = ModalScale(home: try #require(PitchClass(name: "G")), mode: .mixolydian)
            .fromPentatonic
        let locrian = ModalScale(home: try #require(PitchClass(name: "B")), mode: .locrian)
            .fromPentatonic

        // Assert
        #expect(
            dorian?.pentatonic
                == Scale(key: try #require(PitchClass(name: "A")), type: .minorPentatonic))
        #expect(dorian?.added == ["B", "F♯"])
        #expect(
            ModalScale(home: PitchClass(6), mode: .lydian).fromPentatonic?.name
                == "G♭ major pentatonic")
        #expect(mixolydian?.added == ["C", "F"])
        #expect(locrian == nil)
    }

    @Test func aNoteInTheFamilyIsWrittenOnTheCircleAsTheFamilyWritesIt() throws {
        // Arrange: C♯ Phrygian, whose notes are A major's
        let phrygian = ModalScale(home: try #require(PitchClass(name: "C♯")), mode: .phrygian)

        // Act
        let names = [1, 8, 6].map { phrygian.circleName(PitchClass($0)) }

        // Assert: C♯ and G♯ as A major writes them, F♯ as it is
        #expect(names == ["C♯", "G♯", "F♯"])
    }

    @Test func aNoteOutsideTheFamilyIsWrittenOnTheCircleAsItsKeyIs() throws {
        // Arrange: C Dorian, whose notes are B♭ major's
        let dorian = ModalScale(home: try #require(PitchClass(name: "C")), mode: .dorian)

        // Act: D♭ and F♯ aren't B♭ major's
        let names = [1, 6].map { dorian.circleName(PitchClass($0)) }

        // Assert: as the circle of fifths writes their keys, never C♯ as
        // C♯ Dorian would be
        #expect(names == ["D♭", "F♯"])
    }

    @Test func aNoteOnTheCircleShowsTheKeyWrittenAsItIsUnlessThatHasSevenMarks() throws {
        // Arrange: C♯ Phrygian, whose notes are A major's, and G♭ Ionian,
        // as G♭ major writes it
        let phrygian = ModalScale(home: try #require(PitchClass(name: "C♯")), mode: .phrygian)
        let ionian = try #require(Key(named: "G♭")).mode(.ionian)

        // Act
        let sharps = [1, 8, 6].map { phrygian.familyKey(at: PitchClass($0)).name }
        let flats = [6, 11].map { ionian.familyKey(at: PitchClass($0)).name }

        // Assert: the circle's D♭ and B for C♯ and C♭, never seven sharps
        // or flats; G♯ major has no signature, so A♭'s
        #expect(sharps == ["D♭ major", "A♭ major", "F♯ major"])
        #expect(flats == ["G♭ major", "B major"])
    }

    /// A mode and what the fretboard's key says of its diamonds.
    struct MarkedMode: Sendable, CustomTestStringConvertible {
        let home: String
        let mode: Mode
        let said: String?

        var testDescription: String { "\(home) \(mode.name)" }
    }

    @Test(arguments: [
        MarkedMode(
            home: "G", mode: .mixolydian,
            said: "F (♭7): the note that turns G major into G Mixolydian"),
        MarkedMode(
            home: "D", mode: .dorian,
            said: "B (raised 6th): the note that turns D minor into D Dorian"),
        MarkedMode(
            home: "F♯", mode: .dorian,
            said: "D♯ (raised 6th): the note that turns F♯ minor into F♯ Dorian"),
        MarkedMode(
            home: "B", mode: .locrian,
            said: "C (♭2) and F (♭5): the notes that turn B minor into B Locrian"),
        MarkedMode(home: "G", mode: .ionian, said: nil),
    ])
    func whatMakesTheModeNamesEachChangedNoteAndWhatItChanges(_ marked: MarkedMode) throws {
        // Arrange
        let scale = ModalScale(home: try #require(PitchClass(name: marked.home)), mode: marked.mode)

        // Act
        let said = scale.whatMakesIt

        // Assert
        #expect(said == marked.said)
    }

    @Test func aModePlaysItsParentKeysNotes() {
        // Arrange
        let gMixolydian = ModalScale(home: PitchClass(7), mode: .mixolydian)

        // Act
        let playsCMajors = gMixolydian.playsTheNotes(of: Key(PitchClass(0)))
        let playsGMajors = gMixolydian.playsTheNotes(of: Key(PitchClass(7)))

        // Assert
        #expect(playsCMajors)
        #expect(!playsGMajors)
    }

    /// A song on G that isn't in G major, listed with G major by its home.
    @Test(arguments: [
        (Mode.mixolydian, 7, true),
        (Mode.aeolian, 7, true),
        (Mode.dorian, 7, true),
        (Mode.ionian, 7, false),
        (Mode.mixolydian, 9, false),
    ])
    func aModeOnAKeysTonicSharesOnlyItsHome(mode: Mode, home: Int, sharesOnlyTheHome: Bool) {
        // Arrange
        let scale = ModalScale(home: PitchClass(home), mode: mode)

        // Act
        let shares = scale.sharesOnlyTheHome(of: Key(PitchClass(7)).scale(on: .major))

        // Assert
        #expect(shares == sharesOnlyTheHome)
    }

    @Test(arguments: [
        (Mode.mixolydian, 7, String?("G Mixolydian: F, not F♯")),
        (.aeolian, 7, "G minor: B♭, E♭ and F, not B, E and F♯"),
        (.dorian, 7, "G Dorian: B♭ and F, not B and F♯"),
        (.ionian, 7, nil),
        (.mixolydian, 2, nil),
    ])
    func aSongOnAKeysTonicSaysWhatItPlaysInsteadOfTheKeysNotes(
        mode: Mode, home: Int, said: String?
    ) {
        // Arrange: listed under G major
        let scale = ModalScale(home: PitchClass(home), mode: mode)

        // Act
        let named = scale.named(beside: Key(PitchClass(7)).scale(on: .major))

        // Assert
        #expect(named == said)
    }

    @Test func aSongBesideAKeyIsWrittenFromTheKeysHome() throws {
        // Arrange: C♯ Mixolydian, listed under D♭ major
        let scale = ModalScale(home: PitchClass(1), mode: .mixolydian)
        let key = try #require(Key(named: "D♭"))

        // Act
        let named = scale.named(beside: key.scale(on: .major))

        // Assert
        #expect(named == "D♭ Mixolydian: C♭ (played as B), not C")
    }

    @Test(arguments: [
        (Mode.dorian, 4, String?("E Dorian: C♯, not C")),
        (.ionian, 4, "E major: G♯, C♯ and D♯, not G, C and D"),
        (.aeolian, 4, nil),
        (.aeolian, 7, nil),
    ])
    func aSongOnAMinorKeysHomeSaysWhatItPlaysInsteadOfTheMinorsNotes(
        mode: Mode, home: Int, said: String?
    ) {
        // Arrange: listed under E minor, chosen at G major's place
        let scale = ModalScale(home: PitchClass(home), mode: mode)

        // Act
        let named = scale.named(beside: Key(PitchClass(7)).scale(on: .relativeMinor))

        // Assert
        #expect(named == said)
    }

    @Test(arguments: [(Mode.dorian, 4, true), (.ionian, 4, true), (.aeolian, 4, false)])
    func aModeOnAMinorKeysHomeSharesOnlyItsHome(
        mode: Mode, home: Int, sharesOnlyTheHome: Bool
    ) {
        // Arrange: beside E minor; E Aeolian is E minor itself
        let scale = ModalScale(home: PitchClass(home), mode: mode)

        // Act
        let shares = scale.sharesOnlyTheHome(of: Key(PitchClass(7)).scale(on: .relativeMinor))

        // Assert
        #expect(shares == sharesOnlyTheHome)
    }

    @Test(arguments: [
        (Mode.ionian, 7, 0, "1: G major"), (.ionian, 7, 6, "7: F sharp diminished"),
        (.mixolydian, 7, 6, "flat 7: F major"), (.aeolian, 4, 2, "flat 3: G major"),
    ])
    func aChordIsSaidByItsDegreeThenItsName(
        mode: Mode, home: Int, degree: Int, said: String
    ) {
        // Arrange
        let scale = ModalScale(home: PitchClass(home), mode: mode)

        // Act
        let spoken = scale.chords()[degree].spoken

        // Assert: as VoiceOver hears a chord button, its quality the
        // name's to say
        #expect(spoken == said)
    }
}
