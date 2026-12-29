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

    /// A chord's notes stay on one line where a question's text says them,
    /// "(F A C)", never "(F A" over "C)", as a narrow window broke them;
    /// its answer, which the journal keeps as the choice made and matches
    /// against today's choices, keeps plain spaces.
    @Test(arguments: [
        ("chords.notes.F", "F\u{00A0}A\u{00A0}C"), ("chords.spell.F", "F\u{00A0}A\u{00A0}C"),
        ("chords.notes.Am7", "A\u{00A0}C\u{00A0}E\u{00A0}G"),
    ])
    func aChordsNotesAreSaidOnOneLine(id: String, unbroken: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(
            (question.prompt + question.explanation).contains(unbroken),
            "\(question.prompt) \(question.explanation)")
        #expect(!question.answer.contains("\u{00A0}"), "\(question.answer)")
    }

    @Test func aShapesWhySaysItsChordsNotesOnOneLine() throws {
        // Act: the open E, a box or dots
        let shape = try #require(
            QuizBank.all.first { $0.prompt == "What chord is this?" && $0.answer == "E" })

        // Assert
        #expect(shape.explanation.contains("(E\u{00A0}G♯\u{00A0}B)"), "\(shape.explanation)")
    }

    /// "the dots on the neck low string to high" ran the neck into the
    /// order it is read in; a comma sets the order apart.
    @Test(arguments: ["the dots on the neck", "the chord box"])
    func aShapesWhySaysTheOrderItIsReadIn(shownAs: String) {
        // Act
        let shapes = QuizBank.all.filter {
            $0.prompt == "What chord is this?" && $0.explanation.hasPrefix("Reading \(shownAs)")
        }

        // Assert
        #expect(!shapes.isEmpty)
        for shape in shapes {
            #expect(
                shape.explanation.hasPrefix("Reading \(shownAs), low string to high: "),
                "\(shape.explanation)")
        }
    }
}
