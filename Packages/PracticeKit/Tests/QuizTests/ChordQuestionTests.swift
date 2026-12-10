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
}
