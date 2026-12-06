import Practice
import Testing
import Theory

struct ChordChangesTests {
    private static func progression(_ symbols: String) throws -> [Chord] {
        try symbols.split(separator: " ").map { try #require(Chord(symbol: String($0))) }
    }

    @Test(arguments: [
        ("A♭m→E", "G♯m→E"), ("D♭m7→A", "C♯m7→A"), ("G→D", "G→D"), ("not a change", "not a change"),
    ])
    func olderSpellingsAreRespelled(id: String, respelled: String) {
        // Act & Assert
        #expect(ChordChange.respelled(id) == respelled)
    }

    @Test func eachChangeIsCountedIncludingBackToTheStart() throws {
        // Arrange: G D Em C, repeated
        let chords = try Self.progression("G D Em C G D Em C")

        // Act
        let changes = ChordChanges.ranked(progression: chords, best: [:])

        // Assert
        #expect(changes.map(\.change.id) == ["G→D", "D→Em", "Em→C", "C→G"])
        #expect(changes.map(\.frequency) == [2, 2, 2, 2])
    }

    @Test func theSlowestChangeComesFirst() throws {
        // Arrange
        let chords = try Self.progression("G D Em C")

        // Act
        let changes = ChordChanges.ranked(
            progression: chords, best: ["G→D": 40, "D→Em": 22, "Em→C": 35, "C→G": 30])

        // Assert
        #expect(changes.first?.change.id == "D→Em")
        #expect(changes.map(\.best) == [22, 30, 35, 40])
    }

    @Test func undrilledChangesComeFirstMostFrequentFirst() throws {
        // Arrange: C→G comes three times
        let chords = try Self.progression("C G C G C G Am F")

        // Act
        let changes = ChordChanges.ranked(progression: chords, best: ["G→C": 50])

        // Assert
        #expect(changes.first?.change.id == "C→G")
        #expect(changes.first?.frequency == 3)
        #expect(changes.last?.change.id == "G→C")
    }

    @Test func aRepeatedChordIsNotAChange() throws {
        // Arrange
        let chords = try Self.progression("A A D")

        // Act
        let changes = ChordChanges.ranked(progression: chords, best: [:])

        // Assert
        #expect(Set(changes.map(\.change.id)) == ["A→D", "D→A"])
    }

    @Test func oneChordHasNoChanges() throws {
        // Act & Assert
        #expect(ChordChanges.ranked(progression: try Self.progression("E"), best: [:]).isEmpty)
    }

    @Test func theLoopThatRepeatsMostIsTheSongsProgression() throws {
        // Arrange: a chord before the loop, then G D Em C three times
        let found = try Self.progression("Am G D Em C G D Em C G D Em C")

        // Act
        let loop = ChordChanges.mostRepeatedLoop(in: found)

        // Assert
        #expect(loop?.map(\.symbol) == ["G", "D", "Em", "C"])
    }

    @Test func aShorterLoopWinsWhenItCoversAsMuch() throws {
        // Arrange
        let found = try Self.progression("G C G C G C G C")

        // Act
        let loop = ChordChanges.mostRepeatedLoop(in: found)

        // Assert
        #expect(loop?.map(\.symbol) == ["G", "C"])
    }

    @Test func chordsThatNeverRepeatHaveNoLoop() throws {
        // Arrange
        let found = try Self.progression("G D Em C")

        // Act
        let loop = ChordChanges.mostRepeatedLoop(in: found)

        // Assert
        #expect(loop == nil)
    }

    @Test func aLoopNeverEndsOnTheChordItStartsWith() throws {
        // Arrange: G D G, twice, would change G to G going round
        let found = try Self.progression("G D G C G D G C")

        // Act
        let loop = ChordChanges.mostRepeatedLoop(in: found)

        // Assert
        #expect(loop?.map(\.symbol) == ["G", "D", "G", "C"])
    }
}
