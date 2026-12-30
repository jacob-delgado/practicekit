import Testing
import Theory

struct OutsideChordTests {
    private static let dMajor = ModalScale(home: PitchClass(2), mode: .ionian)
    private static let dMinor = ModalScale(home: PitchClass(2), mode: .aeolian)

    private static func chords(_ symbols: [String]) throws -> [Chord] {
        try symbols.map { try #require(Chord(symbol: $0)) }
    }

    private static func key(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    /// A progression in a key, and what a test expects of it.
    struct Example: Sendable {
        let home: String
        let mode: Mode
        let chords: [String]
        let expected: [String]

        init(_ home: String, _ mode: Mode, _ chords: [String], _ expected: String...) {
            self.home = home
            self.mode = mode
            self.chords = chords
            self.expected = expected
        }
    }

    @Test(arguments: [
        (["D", "C", "G"], "C (♭VII), borrowed"),
        (["D", "Bb", "G"], "B♭ (♭VI), borrowed"),
        (["D", "F", "G"], "F (♭III), borrowed"),
        (["D", "Gm", "D"], "Gm (iv), borrowed"),
        (["D", "Am", "G"], "Am (v), borrowed"),
        (["D", "E", "D"], "E (II), borrowed"),
        (["D", "E7", "A"], "E7 (V of V)"),
        (["D", "E", "A"], "E (V of V)"),
        (["D", "F#7", "Bm"], "F♯7 (V of vi)"),
        (["D", "B7", "Em"], "B7 (V of ii)"),
        (["D", "D7", "G"], "D7 (V of IV)"),
        (["D", "Eb", "D"], "E♭ (♭II), outside the key"),
        (["D", "Ebdim", "Em"], "D♯dim (passing)"),
        (["D", "Fdim", "Em"], "Fdim (passing)"),
        (["D", "F#dim", "G"], "F♯dim (passing)"),
    ])
    func aMajorKeyNamesEachChordOutsideItAsAMusicianWould(
        progression: [String], label: String
    ) throws {
        // Arrange
        let chords = try Self.chords(progression)

        // Act
        let outside = Self.dMajor.outsideChords(of: chords)

        // Assert
        #expect(outside.map(\.label) == [label])
    }

    @Test(arguments: [
        (["Dm", "G", "Dm"], "G (IV), borrowed"),
        (["Dm", "A7", "D"], "D (I), borrowed"),
        (["Dm", "D", "Gm"], "D (V of iv)"),
        (["Dm", "E7", "A"], "E7 (V of V)"),
        (["Dm", "Eb", "Dm"], "E♭ (♭II), borrowed"),
        (["Dm", "Bdim", "C"], "Bdim (passing)"),
    ])
    func aMinorKeyNamesEachChordOutsideItAsAMusicianWould(
        progression: [String], label: String
    ) throws {
        // Arrange
        let chords = try Self.chords(progression)

        // Act
        let outside = Self.dMinor.outsideChords(of: chords)

        // Assert
        #expect(outside.map(\.label) == [label])
    }

    /// Keys a guitar tuned down a half step plays in, and a chord on the
    /// flat fifth: each numeral counted from its root's degree, the chord
    /// named as it sounds.
    static let degrees: [Example] = [
        Example("Eb", .ionian, ["Eb", "B", "Ab"], "B (♭VI), borrowed"),
        Example("Ab", .ionian, ["Ab", "E", "Db"], "E (♭VI), borrowed"),
        Example("Db", .ionian, ["Db", "B", "Gb"], "B (♭VII), borrowed"),
        Example("Eb", .aeolian, ["Ebm", "E", "Ebm"], "E (♭II), borrowed"),
        Example("E", .aeolian, ["Em", "Bb5", "A5"], "B♭5 (♭V5), outside the key"),
        Example("E", .ionian, ["E", "Bb", "A"], "B♭ (♭V), outside the key"),
        Example("A", .aeolian, ["Am", "Eb", "Am"], "E♭ (♭V), outside the key"),
        Example("A", .dorian, ["Am", "D", "E", "Am"], "E (V), borrowed"),
        Example("Db", .ionian, ["Db", "G", "Gb"], "G (♯IV), outside the key"),
        Example("F", .ionian, ["F", "B", "Bb"], "B (♯IV), outside the key"),
        Example("Bb", .aeolian, ["Bbm", "E", "Bbm"], "E (♯IV), outside the key"),
        Example("E", .ionian, ["E", "Ddim", "A"], "Ddim (♭vii°), outside the key"),
        Example("E", .ionian, ["E", "Bb7", "A"], "B♭7 (♭V7), outside the key"),
        Example("D", .ionian, ["D", "Ab7", "G"], "A♭7 (♭V7), outside the key"),
        Example("E", .ionian, ["E", "A#m", "A"], "A♯m (♯iv), outside the key"),
        Example("F#", .ionian, ["F#", "Cm", "F#"], "Cm (♭v), outside the key"),
    ]

    @Test(arguments: degrees)
    func aRootIsCountedFromItsDegree(example: Example) throws {
        // Arrange
        let key = try Self.key(example.home, example.mode)
        let chords = try Self.chords(example.chords)

        // Act
        let outside = key.outsideChords(of: chords)

        // Assert
        #expect(outside.map(\.label) == example.expected)
    }

    /// A passing chord on the key's own note keeps its letter; else it
    /// takes the letter beside the chord it passes into.
    static let passing: [Example] = [
        Example("C", .ionian, ["C", "Adim", "Ab"], "Adim (passing)"),
        Example("D", .ionian, ["D", "Bdim", "Bb"], "Bdim (passing)"),
        Example("C", .aeolian, ["Cm", "Gdim", "F#7"], "Gdim (passing)"),
        Example("B", .ionian, ["B", "G#dim", "Adim"], "G♯dim (passing)"),
        Example("Db", .ionian, ["Db", "G#dim", "G7"], "G♯dim (passing)"),
        Example("D", .ionian, ["D", "Ebdim", "Em"], "D♯dim (passing)"),
        Example("A", .aeolian, ["Am", "G", "F#m7b5", "F"], "F♯m7♭5 (passing)"),
        Example("C", .aeolian, ["Cm", "Bb", "Adim", "Ab"], "Adim (passing)"),
        Example("E", .aeolian, ["Em", "C#m7b5", "C"], "C♯m7♭5 (passing)"),
        Example("Ab", .ionian, ["Ab", "Ddim", "Db"], "Ddim (passing)"),
        Example("Db", .ionian, ["Db", "F#dim", "Gm"], "F♯dim (passing)"),
    ]

    @Test(arguments: passing)
    func aPassingChordIsWrittenOnTheKeysLetterOrBesideItsTarget(example: Example) throws {
        // Arrange
        let key = try Self.key(example.home, example.mode)
        let chords = try Self.chords(example.chords)

        // Act
        let outside = key.outsideChords(of: chords)

        // Assert
        #expect(outside.first.map { [$0.label] } == example.expected)
    }

    /// Passing chords and the notes they change, each a fret from the
    /// key's own on that letter.
    static let passingChanges: [Example] = [
        Example("C", .aeolian, ["Cm", "Bb", "Adim", "Ab"], "A"),
        Example("Ab", .ionian, ["Ab", "Ddim", "Db"], "D"),
        Example("A", .aeolian, ["Am", "G", "F#m7b5", "F"], "F♯"),
        Example("Bb", .aeolian, ["Bbm", "Gdim", "Gb"], "G"),
    ]

    @Test(arguments: passingChanges)
    func aPassingChordChangesOnlyTheNotesItMoves(example: Example) throws {
        // Arrange
        let key = try Self.key(example.home, example.mode)
        let chords = try Self.chords(example.chords)

        // Act
        let outside = try #require(key.outsideChords(of: chords).first)

        // Assert
        #expect(outside.changes.map(\.played) == example.expected)
    }

    @Test func aDominantDoesntLeadIntoADiminishedChord() throws {
        // Arrange: A♭7 into C♯dim, vii° in D minor
        let dMinor = try Self.key("D", .aeolian)
        let chords = try Self.chords(["Dm", "Ab7", "C#dim", "Dm"])

        // Act
        let outside = try #require(dMinor.outsideChords(of: chords).first)

        // Assert
        #expect(outside.label == "A♭7 (♭V7), outside the key")
    }

    @Test func aMinorKeyHoldsItsMajorFifthAndTheChordOnItsRaisedSeventh() throws {
        // Arrange: all held but G, which minor borrows
        let chords = try Self.chords(["Dm", "C", "Bb", "F", "Gm", "Am", "A", "A7", "C#dim", "G"])

        // Act
        let outside = Self.dMinor.outsideChords(of: chords)

        // Assert
        #expect(outside.map(\.name) == ["G"])
    }

    @Test func aModesOwnFifthGoingHomeIsBorrowedNotAFifthOfHome() throws {
        // Arrange
        let mixolydian = ModalScale(home: PitchClass(2), mode: .mixolydian)
        let chords = try Self.chords(["D", "C", "A7", "D"])

        // Act
        let outside = mixolydian.outsideChords(of: chords)

        // Assert
        #expect(outside.map(\.label) == ["A7 (V7), borrowed"])
    }

    @Test func aChordLeadingToAChordAModeLendsLeadsToIt() throws {
        // Arrange: E is A Mixolydian's borrowed V, and B7 leads to it
        let mixolydian = try Self.key("A", .mixolydian)
        let chords = try Self.chords(["A", "B7", "E", "A"])

        // Act
        let outside = mixolydian.outsideChords(of: chords)

        // Assert
        #expect(outside.map(\.label) == ["B7 (V of V)", "E (V), borrowed"])
    }

    @Test func aDominantOnTheTritoneLeadingDownAFifthIsWrittenAFifthAboveIt() throws {
        // Arrange: F♯7 is Bm's V, never G♭7
        let cMajor = try Self.key("C", .ionian)
        let chords = try Self.chords(["C", "F#7", "Bm", "C"])

        // Act
        let outside = try #require(cMajor.outsideChords(of: chords).first)

        // Assert
        #expect(outside.label == "F♯7 (V of vii)")
        #expect(outside.changes.map(\.played) == ["F♯", "A♯", "C♯"])
    }

    @Test func aDominantOnTheKeysOwnNoteKeepsItsLetter() throws {
        // Arrange: G♭7, IV in D♭, leading to B, the ♭VII Mixolydian lends
        let dFlat = try Self.key("Db", .ionian)
        let chords = try Self.chords(["Db", "Gb7", "B", "Db"])

        // Act
        let outside = try #require(dFlat.outsideChords(of: chords).first)

        // Assert: its 7th F♭, a fret under the key's F
        #expect(outside.label == "G♭7 (V of ♭VII)")
        #expect(outside.changes.map(\.played) == ["F♭ (played as E)"])
    }

    @Test func aChainOfDominantsEachLeadsToTheNext() throws {
        // Arrange
        let cMajor = try Self.key("C", .ionian)
        let chords = try Self.chords(["C", "E7", "A7", "D7", "G7"])

        // Act
        let outside = cMajor.outsideChords(of: chords)

        // Assert
        #expect(outside.map(\.label) == ["E7 (V of VI)", "A7 (V of II)", "D7 (V of V)"])
    }

    /// The limit is the check: dominants followed chain by chain from
    /// each chord of a thousand would take as good as forever, where the
    /// naming takes milliseconds, and the target's every test runs within
    /// it.
    @Test(.timeLimit(.minutes(1)))
    func aLongSongOfDominantsThatLeadNowhereIsNamedQuickly() throws {
        // Arrange: each a fifth above the next, none ending in the key
        let cMajor = try Self.key("C", .ionian)
        let loop = try Self.chords(["C", "Eb7", "Ab7", "Db7", "Gb"])
        let song = Array(repeating: loop, count: 200).flatMap(\.self)

        // Act
        let outside = cMajor.outsideChords(of: song)

        // Assert
        #expect(outside.map(\.name) == ["E♭7", "A♭7", "D♭7", "G♭"])
    }

    @Test func eachOutsideChordIsNamedOnceInTheOrderItFirstSounds() throws {
        // Arrange
        let chords = try Self.chords(["D", "C", "G", "Eb", "D", "C", "G", "Eb"])

        // Act
        let outside = Self.dMajor.outsideChords(of: chords)

        // Assert
        #expect(outside.map(\.name) == ["C", "E♭"])
    }

    @Test func theLastChordLeadsToTheFirstAsTheSongRepeats() throws {
        // Arrange
        let chords = try Self.chords(["A", "D", "E7"])

        // Act
        let outside = Self.dMajor.outsideChords(of: chords)

        // Assert
        #expect(outside.map(\.label) == ["E7 (V of V)"])
    }

    static let changes: [Example] = [
        Example("D", .ionian, ["C", "D"], "C for C♯, -1"),
        Example("D", .ionian, ["Eb", "D"], "E♭ for E, -1", "B♭ for B, -1"),
        Example("D", .aeolian, ["E7", "D"], "G♯ for G, 1", "B for B♭, 1"),
        Example("D", .ionian, ["Ebdim", "Em"], "D♯ for D, 1"),
        Example("D", .ionian, ["Fdim", "Em"], "F for F♯, -1", "A♭ for A, -1"),
        Example("Eb", .ionian, ["B", "Eb"], "C♭ (played as B) for C, -1", "G♭ for G, -1"),
        Example("Eb", .aeolian, ["E", "Ebm"], "F♭ (played as E) for F, -1"),
        Example("B", .ionian, ["D#7", "G#m"], "F𝄪 (played as G) for F♯, 1"),
        Example("C", .ionian, ["Adim", "Ab"], "E♭ for E, -1"),
        Example("D", .ionian, ["Bdim", "Bb"], "F for F♯, -1"),
        Example("C", .ionian, ["Ddim", "Db"], "A♭ for A, -1"),
        Example("C", .aeolian, ["Gdim", "F#7"], "D♭ for D, -1"),
        Example("Db", .ionian, ["G", "Gb"], "G for G♭, 1", "B for B♭, 1", "D for D♭, 1"),
        Example("E", .ionian, ["Ddim", "A"], "D for D♯, -1", "F for F♯, -1"),
    ]

    @Test(arguments: changes)
    func anOutsideChordChangesTheKeysNotesOnItsLetters(example: Example) throws {
        // Arrange
        let key = try Self.key(example.home, example.mode)
        let chords = try Self.chords(example.chords)

        // Act
        let outside = try #require(key.outsideChords(of: chords).first)

        // Assert
        let changes = outside.changes.map { "\($0.played) for \($0.instead), \($0.frets)" }
        #expect(changes == example.expected)
    }
}
