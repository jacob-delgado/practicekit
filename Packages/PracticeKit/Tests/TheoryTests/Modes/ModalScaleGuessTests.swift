import Testing
import Theory

struct ModalScaleGuessTests {
    private static func chords(_ symbols: String) throws -> [Chord] {
        try symbols.split(separator: " ").map { try #require(Chord(symbol: String($0))) }
    }

    private static func scale(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    @Test(arguments: [
        ("G F C G", "G Mixolydian"), ("Am D Am D", "A Dorian"), ("Am Dm E7 Am", "A Aeolian"),
        ("G D Em C", "G Ionian"), ("G C G C", "G Ionian"),
    ])
    func aSongsChordsNameItsHomeAndMode(progression: String, name: String) throws {
        // Arrange
        let chords = try Self.chords(progression)

        // Act
        let guess = ModalScale.likely(for: chords, heard: nil)

        // Assert
        #expect(guess?.name == name)
    }

    @Test(arguments: [("G", Mode.ionian, "G Ionian"), ("E", Mode.aeolian, "E Aeolian")])
    func theHeardKeySettlesChordsThatFitTwoKeys(home: String, mode: Mode, name: String) throws {
        // Arrange: Em and G are as much E minor as G major
        let chords = try Self.chords("Em G Em G")
        let heard = try Self.scale(home, mode)

        // Act
        let guess = ModalScale.likely(for: chords, heard: heard)

        // Assert
        #expect(guess?.name == name)
    }

    @Test(arguments: 0..<12, [Mode.ionian, .aeolian])
    func aSongThatStartsEndsAndDwellsOnItsHomeKeepsItWhateverIsHeard(
        heardHome: Int, heardMode: Mode
    ) throws {
        // Arrange: G D C F three times, ending on G, and a key heard that
        // may be wrong, as a guess from the sound can be
        let chords = try Self.chords("G D C F G D C F G D C F G")
        let heard = ModalScale(home: PitchClass(heardHome), mode: heardMode)

        // Act
        let guess = ModalScale.likely(for: chords, heard: heard)

        // Assert
        #expect(guess?.name == "G Ionian")
    }

    @Test func withNoChordsTheHeardKeyStands() throws {
        // Arrange
        let heard = try Self.scale("D", .aeolian)

        // Act
        let guess = ModalScale.likely(for: [], heard: heard)

        // Assert
        #expect(guess == heard)
    }

    @Test func withNothingToGoOnThereIsNoGuess() {
        // Act
        let guess = ModalScale.likely(for: [], heard: nil)

        // Assert
        #expect(guess == nil)
    }

    @Test(arguments: [
        ("G", Mode.mixolydian, "F", true), ("G", Mode.ionian, "F", false),
        ("A", Mode.aeolian, "E7", true), ("A", Mode.dorian, "E7", false),
        ("A", Mode.dorian, "D", true), ("C", Mode.ionian, "Bdim", true),
        // A minor song's leading-tone chord, from its major V.
        ("D", Mode.aeolian, "C#dim", true), ("D", Mode.dorian, "C#dim", false),
    ])
    func aScaleHoldsAChordWhoseNotesAreAllInIt(
        home: String, mode: Mode, chord: String, holds: Bool
    ) throws {
        // Arrange
        let scale = try Self.scale(home, mode)
        let symbol = try #require(Chord(symbol: chord))

        // Act & Assert
        #expect(scale.holds(symbol) == holds)
    }

    @Test(arguments: [
        ("G", Mode.ionian, "G major"), ("A", Mode.aeolian, "A minor"),
        ("G", Mode.mixolydian, "G Mixolydian"), ("C#", Mode.dorian, "C♯ Dorian"),
    ])
    func aKeyIsNamedAsPeopleSayIt(home: String, mode: Mode, name: String) throws {
        // Act
        let everyday = try Self.scale(home, mode).everydayName

        // Assert
        #expect(everyday == name)
    }
}
