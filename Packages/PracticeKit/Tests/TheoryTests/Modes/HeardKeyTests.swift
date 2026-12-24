import Testing
import Theory

struct HeardKeyTests {
    private static func key(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    @Test(arguments: [
        ("G", Mode.ionian, -2, "C", "B♭"),
        ("G", Mode.ionian, -2, "G", "F"),
        ("E", Mode.aeolian, 1, "C", "D♭"),
        ("E", Mode.aeolian, 1, "Em", "Fm"),
        ("E♭", Mode.ionian, 1, "A♭", "A"),
        ("G", Mode.ionian, 0, "B♭", "B♭"),
        ("D", Mode.ionian, 0, "B♭", "B♭"),
        ("C", Mode.ionian, 0, "A♭", "A♭"),
        ("C", Mode.ionian, 0, "E♭", "E♭"),
        ("A", Mode.aeolian, 0, "G♯", "G♯"),
        ("G", Mode.ionian, 0, "C♯", "D♭"),
        ("G", Mode.ionian, 0, "C#m", "C♯m"),
        ("C", Mode.ionian, 0, "F#7", "F♯7"),
        ("Db", Mode.ionian, 0, "G", "G"),
        ("C", Mode.ionian, 0, "C#dim", "C♯dim"),
        ("C", Mode.ionian, 0, "G#dim", "G♯dim"),
        ("E♭", Mode.ionian, 0, "B", "B"),
    ])
    func aRecordedChordIsNamedAsHeardAndSpelledInTheHeardKey(
        home: String, mode: Mode, shift: Int, recorded: String, heard: String
    ) throws {
        // Arrange
        let key = HeardKey(recorded: try Self.key(home, mode), shift: KeyShift(semitones: shift))
        let chord = try #require(Chord(symbol: recorded))

        // Act
        let name = key.name(of: chord)

        // Assert
        #expect(name == heard)
    }

    @Test func withTheKeyUnknownAChordIsStillMoved() throws {
        // Arrange
        let key = HeardKey(recorded: nil, shift: .up(2))

        // Act
        let name = key.name(of: try #require(Chord(symbol: "Am7")))

        // Assert
        #expect(name == "Bm7")
    }

    @Test func aChordNamedByEarIsKeptAsTheRecordingHasIt() throws {
        // Arrange: G major up 1, heard in A♭
        let key = HeardKey(recorded: try Self.key("G", .ionian), shift: .up(1))

        // Act
        let recorded = key.recorded(try #require(Chord(symbol: "A♭7")))

        // Assert
        #expect(recorded == Chord(symbol: "G7"))
        #expect(key.name(of: recorded) == "A♭7")
    }

    @Test(arguments: [
        ("D", 0, 66, "F♯4"),
        ("D♭", 0, 66, "G♭4"),
        ("G", -2, 72, "B♭4"),
        ("A", 1, 59, "C4"),
        ("G", 0, 70, "B♭4"),
        ("A♭", 0, 71, "B4"),
    ])
    func aRecordedNoteIsNamedAsHeardWithItsOctave(
        home: String, shift: Int, midi: Int, heard: String
    )
        throws
    {
        // Arrange
        let key = HeardKey(recorded: try Self.key(home, .ionian), shift: KeyShift(semitones: shift))

        // Act
        let name = key.name(ofNote: midi)

        // Assert
        #expect(name == heard)
    }

    @Test func aStringIsNamedAsTunedWhateverTheShift() throws {
        // Arrange: a song in E♭ shifted up 1
        let key = HeardKey(recorded: try Self.key("E♭", .ionian), shift: .up(1))

        // Act
        let name = key.recordedName(ofNote: 63)

        // Assert
        #expect(name == "E♭4")
    }

    @Test func aMinorKeysOutsideNoteIsNamedByItsDegreeAgainstMajor() throws {
        // Arrange: A minor, whose V chord has G♯
        let key = HeardKey(recorded: try Self.key("A", .aeolian), shift: .none)

        // Act
        let name = key.name(ofNote: 68)

        // Assert
        #expect(name == "G♯4")
    }

    /// "Now: G♯", which a guitarist plays in any octave.
    @Test func aNotesPitchIsNamedWithoutItsOctaveAsTheKeySpellsIt() throws {
        // Arrange: a song in A minor shifted up 1, to B♭ minor
        let key = HeardKey(recorded: try Self.key("A", .aeolian), shift: .up(1))

        // Act: the recording's G♯4, heard as A4
        let name = key.pitchName(ofNote: 68)

        // Assert: the 7th of B♭ minor is A
        #expect(name == "A")
    }

    @Test(arguments: [
        ("G", Mode.ionian, 2, "A (up 2 frets)", "A, up 2 frets"),
        ("G", Mode.ionian, 1, "A♭ (up 1 fret)", "A♭, up 1 fret"),
        ("E", Mode.aeolian, 1, "F minor (up 1 fret)", "F minor, up 1 fret"),
        ("G", Mode.mixolydian, 2, "A Mixolydian (up 2 frets)", "A Mixolydian, up 2 frets"),
        ("G", Mode.ionian, 0, "Original", "Original"),
    ])
    func theKeyIsShownAndSpokenAsHeard(
        home: String, mode: Mode, shift: Int, shown: String, spoken: String
    ) throws {
        // Arrange
        let recorded = try Self.key(home, mode)

        // Act
        let key = HeardKey(recorded: recorded, shift: KeyShift(semitones: shift))

        // Assert
        #expect(key.shown == shown)
        #expect(key.spoken == spoken)
    }

    @Test(arguments: [
        ("G", Mode.ionian, 2, "A"),
        ("E", Mode.aeolian, 1, "Fm"),
        ("G", Mode.mixolydian, 2, "A"),
        ("D", Mode.dorian, 0, "Dm"),
        ("G", Mode.ionian, 0, "G"),
    ])
    func theKeyIsShortenedToItsChordSymbol(
        home: String, mode: Mode, shift: Int, short: String
    )
        throws
    {
        // Arrange
        let recorded = try Self.key(home, mode)

        // Act
        let key = HeardKey(recorded: recorded, shift: KeyShift(semitones: shift))

        // Assert
        #expect(key.short == short)
    }

    @Test(arguments: [
        (-1, "Down 1 fret", "Down 1"), (2, "Up 2 frets", "Up 2"), (0, "Original", "Original"),
    ])
    func anUnknownKeyIsShownByItsShift(shift: Int, shown: String, short: String) {
        // Act
        let key = HeardKey(recorded: nil, shift: KeyShift(semitones: shift))

        // Assert
        #expect(key.shown == shown)
        #expect(key.spoken == shown)
        #expect(key.short == short)
    }

    @Test func anUnknownKeysShortFormsAreEveryShiftThePlayerPlays() {
        // Arrange
        let key = HeardKey(recorded: nil, shift: .up(3))

        // Act
        let forms = key.shortFormsAtEveryShift

        // Assert
        #expect(forms.count == 25)
        #expect(Set(forms).isSuperset(of: ["Original", "Down 12", "Up 12", "Up 3"]))
    }

    @Test func aKnownKeysShortFormsAreItsTwelveKeysWhateverTheShift() throws {
        // Arrange
        let recorded = try Self.key("G", .ionian)

        // Act
        let original = HeardKey(recorded: recorded, shift: .none).shortFormsAtEveryShift
        let moved = HeardKey(recorded: recorded, shift: .down(5)).shortFormsAtEveryShift

        // Assert
        #expect(original.count == 12)
        #expect(original.contains("G"))
        #expect(moved == original)
    }

    @Test(arguments: [
        (nil, -1, "down 1 fret"), ("G", 2, "A (up 2 frets)"), (nil, 0, "original"),
    ])
    func theKeyAfterALabelReadsAsAPhrase(home: String?, shift: Int, phrase: String) throws {
        // Arrange
        let recorded = try home.map { try Self.key($0, .ionian) }

        // Act
        let key = HeardKey(recorded: recorded, shift: KeyShift(semitones: shift))

        // Assert: "Key: down 1 fret", as a sentence goes on
        #expect(key.phrase == phrase)
    }

    @Test(arguments: [(2, "C"), (0, "D")])
    func behindACapoChordsAreNamedByTheShapesPlayed(capo: Int, shape: String) throws {
        // Arrange: a song in G shifted up 2, heard in A
        let key = HeardKey(recorded: try Self.key("G", .ionian), shift: .up(2))

        // Act
        let name = key.behind(capo: capo).name(of: try #require(Chord(symbol: "C")))

        // Assert: with the capo on 2, the C shape the recording has
        #expect(name == shape)
    }

    @Test(arguments: [
        ("A", Mode.ionian, 2, "Play G shapes with capo 2; the song stays in A."),
        ("F♯", .aeolian, 2, "Play Em shapes with capo 2; the song stays in F♯ minor."),
    ])
    func behindACapoOfYourOwnTheSongStaysInItsKey(
        home: String, mode: Mode, capo: Int, advice: String
    ) throws {
        // Arrange
        let key = HeardKey(recorded: try Self.key(home, mode), shift: .none)

        // Act
        let said = key.shapesAdvice(capo: capo)

        // Assert
        #expect(said == advice)
    }

    @Test func onAGuitarTunedDownTheShapesSoundAHalfStepLower() throws {
        // Arrange: a song in E♭, on a guitar tuned to E♭ standard
        let key = HeardKey(recorded: try Self.key("E♭", .ionian), shift: .none)

        // Act
        let said = key.shapesAdvice(capo: 2, tuning: .halfStepDown)

        // Assert: capo 2 less the half step down is D shapes
        #expect(
            said
                == "Play D shapes with capo 2 in E♭ standard (half step down); the song stays in E♭."
        )
    }

    /// An open tuning's shapes are its own: none of standard's are named
    /// on it, behind a capo or not.
    @Test func anOpenTuningNamesNoShapes() throws {
        // Arrange: a song in G, on a guitar in open G
        let key = HeardKey(recorded: try Self.key("G", .ionian), shift: .none)

        // Act
        let shapes = key.shapes(behindCapo: 0, in: .openG)
        let advice = key.shapesAdvice(capo: 2, tuning: .openG)

        // Assert
        #expect(shapes == nil)
        #expect(advice == nil)
    }

    @Test func withTheKeyUnknownACapoGivesNoShapes() {
        // Arrange
        let key = HeardKey(recorded: nil, shift: .none)

        // Act
        let said = key.shapesAdvice(capo: 2)

        // Assert
        #expect(said == nil)
    }

    @Test(arguments: [
        ("G", KeyShift.none, "G"), ("G", .up(2), "A (up 2 frets)"), ("E", .none, "E minor"),
    ])
    func theKeyIsNamedAsAGuitaristSaysIt(tonic: String, shift: KeyShift, named: String) throws {
        // Arrange
        let mode: Mode = named.hasSuffix("minor") ? .aeolian : .ionian
        let key = HeardKey(recorded: try Self.key(tonic, mode), shift: shift)

        // Act & Assert
        #expect(key.named == named)
    }

    @Test(arguments: [(KeyShift.none, String?.none), (.down(1), "down 1 fret")])
    func withTheKeyUnknownOnlyTheMoveIsNamed(shift: KeyShift, named: String?) {
        // Arrange
        let key = HeardKey(recorded: nil, shift: shift)

        // Act & Assert
        #expect(key.named == named)
    }
}
