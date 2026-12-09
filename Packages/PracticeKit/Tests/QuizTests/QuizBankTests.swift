import Foundation
import Quiz
import Testing
import Theory

struct QuizBankTests {
    @Test func everyQuestionHasItsOwnID() {
        // Act
        let ids = QuizBank.all.map(\.id)

        // Assert
        #expect(Set(ids).count == ids.count)
    }

    @Test func multipleChoiceHasAtLeastThreeDifferentWrongChoicesAndTrueFalseHasTwo() {
        // Act & Assert
        for question in QuizBank.all {
            switch question.format {
            case .choice:
                let distinct = Set(question.choices).count == question.choices.count
                #expect(
                    distinct && question.choices.count >= 4, "\(question.id): \(question.choices)")
            case .trueFalse:
                #expect(Set(question.choices) == ["True", "False"], "\(question.id)")
            }
        }
    }

    @Test func everyQuestionSaysWhy() {
        // Act & Assert
        for question in QuizBank.all {
            #expect(!question.prompt.isEmpty && !question.explanation.isEmpty, "\(question.id)")
        }
    }

    @Test(arguments: QuizTopic.allCases)
    func everyTopicHasQuestionsAtEveryRank(topic: QuizTopic) {
        // Act & Assert
        for rank in QuizRank.allCases {
            #expect(!QuizBank.questions(of: topic, at: rank).isEmpty, "\(topic) \(rank)")
        }
    }

    @Test func fretboardDotsStayWithinTheirRanksFrets() {
        // Arrange
        let highest: [QuizRank: Int] = [
            .beginner: 5, .developing: 7, .intermediate: 12, .advanced: 20, .expert: 20,
        ]

        // Act & Assert
        for question in QuizBank.all where question.topic == .fretboard {
            guard case .fretboard(let notes) = question.presentation else { continue }
            let top = notes.map(\.fret).max() ?? 0
            #expect(top <= highest[question.rank] ?? 0, "\(question.id)")
        }
    }

    @Test func aChordShapeShownOnTheNeckKeepsTheStringsItMutes() throws {
        // Arrange
        let onTheNeck = QuizBank.all.compactMap { question -> ChordVoicing? in
            guard case .chordOnNeck(let chord) = question.presentation else { return nil }
            return chord
        }

        // Act: open A, x02220
        let openA = try #require(onTheNeck.first { $0.name == "A" && $0.shape == .open })

        // Assert
        #expect(openA.voicing.mutedStrings == [6])
    }

    @Test func everyLinkedCardExists() {
        // Arrange
        let cards = Set(Cards.all.map(\.id))

        // Act & Assert
        for question in QuizBank.all {
            guard let card = question.cardID else { continue }
            #expect(cards.contains(card), "\(question.id) → \(card)")
        }
    }

    /// The bank is reviewed as student, teacher and music professor, so
    /// docs/quiz-bank.md lists it; this keeps the list and the generator equal.
    @Test func theReviewedListMatchesTheGenerator() throws {
        // Arrange
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = root.appending(path: "docs/quiz-bank.md")

        // Act
        let expected = QuizBank.document
        if ProcessInfo.processInfo.environment["PRACTICEKIT_WRITE_QUIZ_BANK"] != nil {
            try expected.write(to: file, atomically: true, encoding: .utf8)
        }

        // Assert
        #expect(try String(contentsOf: file, encoding: .utf8) == expected)
    }
}
