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

    /// "Semitone" is jargon to a beginner; a guitarist counts half steps,
    /// a fret each.
    @Test func noQuestionSaysSemitone() {
        // Act & Assert
        for question in QuizBank.all {
            let words = ([question.prompt, question.explanation] + question.choices)
                .joined(separator: " ")
            #expect(!words.localizedCaseInsensitiveContains("semitone"), "\(question.id)")
        }
    }

    @Test(arguments: [
        ("ear.direction.up.4", "The second note went up 4 half steps (4 frets)."),
        ("ear.same.1", "The second note was 1 half step (1 fret) higher."),
        (
            "ear.majorMinor.minor.true",
            "It was minor: its third is 3 half steps (3 frets) above the root, which sounds darker."
        ),
    ])
    func aBeginnerHearsHowManyHalfStepsAndFrets(id: String, explanation: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.rank == .beginner)
        #expect(question.explanation == explanation)
    }

    @Test(arguments: [
        (
            "keys.inKey.C.F♯", "F♯ is in the C major scale.",
            "The C major scale is C D E F G A B: it has F, not F♯."
        ),
        (
            "keys.inKey.G.F♯", "F♯ is in the G major scale.",
            "The G major scale is G A B C D E F♯, so F♯ is in it."
        ),
    ])
    func aNoteIsSaidToBeInAScale(id: String, statement: String, explanation: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.prompt == statement)
        #expect(question.explanation == explanation)
    }

    @Test(arguments: [
        ("chords.notes.E", "E G♯ B is E major: "), ("chords.notes.Am", "A C E is A minor: "),
        ("chords.spell.C", "C major stacks "),
    ])
    func whyNamesAMajorOrMinorChordInFull(id: String, opening: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.explanation.hasPrefix(opening), "\(question.explanation)")
    }

    @Test func aShapesWhyNamesItsChordInFull() throws {
        // Act: the open E, a box or dots
        let shape = try #require(
            QuizBank.all.first { $0.prompt == "What chord is this?" && $0.answer == "E" })

        // Assert
        #expect(
            shape.explanation.contains("Those are the notes of E major (E G♯ B), with E lowest."),
            "\(shape.explanation)")
    }

    @Test(arguments: [
        ("circle.isRelative.C.A", "A minor is the relative minor of C major."),
        ("circle.sameNotes.F♯.G♭", "F♯ major and G♭ major sound the same."),
    ])
    func aKeyIsNamedAsAKey(id: String, statement: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.prompt == statement)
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
