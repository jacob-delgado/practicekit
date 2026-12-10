import Quiz
import Testing
import Theory

struct KeyQuestionTests {
    /// A double sharp or flat among the choices is ruled out on sight,
    /// since no key a beginner meets has one: a wrong scale is a single
    /// sharp or flat off, as B for B♭ in G♭ major.
    @Test func noWrongChoiceHasADoubleSharpOrFlatTheAnswerLacks() {
        // Arrange
        let doubles: Set<Character> = ["𝄫", "𝄪"]

        // Act
        let offending = QuizBank.all.filter { question in
            !question.answer.contains(where: doubles.contains)
                && question.choices.dropFirst().contains { $0.contains(where: doubles.contains) }
        }

        // Assert
        #expect(offending.isEmpty, "\(offending.map(\.id))")
    }

    /// A wrong scale that names one pitch twice, as B and C♭ in G♭ major,
    /// is ruled out on sight as surely as a double sharp is.
    @Test func noWrongScaleNamesOnePitchTwice() {
        // Arrange
        let scales = QuizBank.all.filter {
            $0.id.hasPrefix("keys.scale.") || $0.id.hasPrefix("keys.minorScale.")
        }

        // Act
        let offending = scales.filter { question in
            question.choices.contains { choice in
                let pitches = choice.split(separator: " ").compactMap {
                    PitchClass(name: String($0))
                }
                return Set(pitches).count != 7
            }
        }

        // Assert
        #expect(!scales.isEmpty)
        #expect(offending.isEmpty, "\(offending.map { "\($0.id): \($0.choices)" })")
    }
}
