import Testing
import Theory

struct OutsideChordWordsTests {
    private static let dMajor = ModalScale(home: PitchClass(2), mode: .ionian)

    private static func chords(_ symbols: [String]) throws -> [Chord] {
        try symbols.map { try #require(Chord(symbol: $0)) }
    }

    private static func key(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    @Test(arguments: [
        (
            ["D", "C", "G"],
            "C (♭VII) is borrowed. While C plays, play the note C in place of C♯, a fret lower."
        ),
        (
            ["D", "E7", "A"],
            "E7 (V of V) leads to A. While E7 plays, play the note G♯ in place of G, a fret higher. G♯ steps up to A."
        ),
        (
            ["D", "Ebdim", "Em"],
            "D♯dim (passing) steps up into Em. While D♯dim plays, play the note D♯ in place of D, a fret higher. D♯ steps up to E."
        ),
        (
            ["D", "Fdim", "Em"],
            "Fdim (passing) steps down into Em. While Fdim plays, play the notes F and A♭ in place of F♯ and A, a fret lower. F steps down to E."
        ),
        (
            ["D", "Eb", "D"],
            "E♭ (♭II) is outside the key. While E♭ plays, play the notes E♭ and B♭ in place of E and B, a fret lower."
        ),
    ])
    func theSentenceSaysWhatTheChordDoesAndWhatToPlayWhileItSounds(
        progression: [String], sentence: String
    ) throws {
        // Arrange
        let chords = try Self.chords(progression)

        // Act
        let outside = try #require(Self.dMajor.outsideChords(of: chords).first)

        // Assert
        #expect(outside.sentence(in: nil) == sentence)
    }

    /// A section sounds in the borrowing mode only when every chord played
    /// there is in it: a verse of D C G sounds Mixolydian, one with A (and
    /// its C♯) or B♭ doesn't.
    @Test(arguments: [
        (["D", "C", "G"], "Verse", "The verse borrows C (♭VII), so it sounds Mixolydian."),
        (["D", "C", "G", "A"], "Verse", "The verse borrows C (♭VII)."),
        (["D", "C", "Bb"], "Part 2", "Part 2 borrows C (♭VII)."),
    ])
    func aChordHeardInOneSectionOnlyIsSaidToBeThere(
        sectionChords: [String], name: String, summary: String
    ) throws {
        // Arrange
        let chords = try Self.chords(["D", "C", "G"])
        let section = OutsideChord.Section(name: name, chords: try Self.chords(sectionChords))

        // Act
        let outside = try #require(Self.dMajor.outsideChords(of: chords).first)

        // Assert
        #expect(outside.sentence(in: section).hasPrefix(summary + " While C plays"))
    }

    @Test func aChordThatIsntBorrowedIsSaidToBeInItsSection() throws {
        // Arrange
        let chords = try Self.chords(["D", "E7", "A"])
        let section = OutsideChord.Section(name: "Bridge", chords: chords)

        // Act
        let outside = try #require(Self.dMajor.outsideChords(of: chords).first)

        // Assert
        #expect(outside.sentence(in: section).hasPrefix("In the bridge, E7 (V of V) leads to A."))
    }

    @Test func aDiminishedChordNamesNoModeForItsSection() throws {
        // Arrange: ♯iv° approaches home; it doesn't make the verse Lydian
        let cMajor = try Self.key("C", .ionian)
        let chords = try Self.chords(["C", "F#dim", "C", "G"])
        let section = OutsideChord.Section(name: "Verse", chords: chords)

        // Act
        let outside = try #require(cMajor.outsideChords(of: chords).first)

        // Assert
        #expect(outside.sentence(in: section).hasPrefix("The verse borrows F♯dim (♯iv°). While"))
    }

    @Test func aDorianKeysBorrowedFifthNamesNoMode() throws {
        // Arrange: minor counts E as its V, but E's G♯ is major's
        let dorian = try Self.key("A", .dorian)
        let chords = try Self.chords(["Am", "D", "E", "Am"])
        let section = OutsideChord.Section(name: "Verse", chords: chords)

        // Act
        let outside = try #require(dorian.outsideChords(of: chords).first)

        // Assert
        #expect(outside.sentence(in: section).hasPrefix("The verse borrows E (V). While"))
    }

    @Test(arguments: [
        (
            ["D", "C", "G"],
            "C major (flat 7) is borrowed. While C major plays, play the note C in place of C sharp, a fret lower."
        ),
        (
            ["D", "E7", "A"],
            "E seven (5 of 5) leads to A major. While E seven plays, play the note G sharp in place of G, a fret higher. G sharp steps up to A."
        ),
    ])
    func voiceOverHearsTheNumeralsAndSharpsAsWords(progression: [String], spoken: String) throws {
        // Arrange
        let chords = try Self.chords(progression)

        // Act
        let outside = try #require(Self.dMajor.outsideChords(of: chords).first)

        // Assert
        #expect(outside.spokenSentence(in: nil) == spoken)
    }

    @Test(arguments: [
        (
            ["D", "C", "G"],
            "♭VII is built on C, a fret below C♯, the 7th note of the D major scale. It's borrowed from D Mixolydian, which has the same home note. Songs do this often: strum it as written."
        ),
        (
            ["D", "Gm", "D"],
            "iv is built on G, the 4th note of the D major scale. It's borrowed from D minor, which has the same home note. Songs do this often: strum it as written."
        ),
        (["D", "E7", "A"], "E7 is A's own V: it pulls to A as A pulls home to D."),
        (
            ["D", "Ebdim", "Em"],
            "D♯dim is a diminished chord a fret below Em: it sounds tense, then slides up into it."
        ),
        (
            ["D", "Eb", "D"],
            "♭II is built on E♭, a fret below E, the 2nd note of the D major scale. It's outside D major and the modes it usually borrows from, but songs use such chords now and then: strum it as written."
        ),
    ])
    func eachKindIsExplainedForSomeoneNewToKeys(progression: [String], explanation: String) throws {
        // Arrange
        let chords = try Self.chords(progression)

        // Act
        let outside = try #require(Self.dMajor.outsideChords(of: chords).first)

        // Assert
        #expect(outside.explanation == explanation)
    }

    /// The mode a chord comes from, as a teacher names it: a mode a note
    /// from the key's, else the parallel major or minor, written as the
    /// app writes that key.
    @Test(arguments: [
        ("D", Mode.ionian, ["D", "F", "G"], "It's borrowed from D minor,"),
        ("D", Mode.aeolian, ["Dm", "A7", "D"], "It's borrowed from D major,"),
        ("Db", Mode.ionian, ["Db", "A", "Gb"], "It's borrowed from C♯ minor,"),
    ])
    func aBorrowedChordNamesTheModeATeacherWould(
        home: String, mode: Mode, progression: [String], borrowed: String
    ) throws {
        // Arrange
        let key = try Self.key(home, mode)
        let chords = try Self.chords(progression)

        // Act
        let outside = try #require(key.outsideChords(of: chords).first)

        // Assert
        #expect(outside.explanation.contains(borrowed))
    }

    @Test func aScaleNoteWithADoubleSharpIsGlossed() throws {
        // Arrange: G♯ major's 7th note is F𝄪
        let gSharpMinor = try Self.key("G#", .aeolian)
        let chords = try Self.chords(["G#m", "F#m", "G#m"])

        // Act
        let outside = try #require(gSharpMinor.outsideChords(of: chords).first)

        // Assert
        #expect(
            outside.explanation.hasPrefix("♭vii is built on F♯, a fret below F𝄪 (played as G),"))
    }

    @Test func voiceOverHearsTheExplanationsNumeralAsADegree() throws {
        // Arrange
        let chords = try Self.chords(["D", "C", "G"])

        // Act
        let outside = try #require(Self.dMajor.outsideChords(of: chords).first)

        // Assert
        #expect(outside.spokenExplanation.hasPrefix("flat 7 is built on C, a fret below C sharp,"))
    }
}
