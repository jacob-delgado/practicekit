import Quiz
import Testing
import Theory

struct ChordQuestionTests {
    /// A beginner knows open major and minor chords; a seventh, a
    /// diminished or a suspended chord among the choices is a name they
    /// haven't met.
    @Test func aBeginnersChordQuestionOffersOnlyMajorAndMinorChords() {
        // Act
        let beginners = QuizBank.all.filter { $0.topic == .chords && $0.rank == .beginner }

        // Assert
        #expect(!beginners.isEmpty)
        for question in beginners {
            let chords = question.choices.compactMap { Chord(symbol: $0) }
            #expect(
                chords.allSatisfy { [.major, .minor].contains($0.quality) },
                "\(question.id): \(question.choices)")
        }
    }

    /// A beginner knows eight chords: a wrong name is another of them,
    /// the one whose shape the chord is mistaken for first (E for Em, one
    /// finger apart), never a chord they haven't met, as C♯ or Esus4.
    @Test(arguments: [
        ("C", "Am"), ("G", "Em"), ("D", "Dm"), ("A", "Am"), ("E", "Em"), ("Am", "C"),
        ("Em", "E"), ("Dm", "D"),
    ])
    func aBeginnersShapeIsMistakenForAnotherFirstChord(answer: String, nearest: String) throws {
        // Arrange
        let firstChords: Set = ["C", "G", "D", "A", "E", "Am", "Em", "Dm"]

        // Act
        let shape = try #require(
            QuizBank.all.first {
                $0.prompt == "What chord is this?" && $0.rank == .beginner && $0.answer == answer
            })

        // Assert
        #expect(shape.choices[1] == nearest)
        #expect(shape.choices.count >= 4)
        #expect(Set(shape.choices.dropFirst()).isSubset(of: firstChords), "\(shape.choices)")
    }
}
