import Foundation
import PracticeVocabulary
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

    @Test func multipleChoiceHasAtLeastThreeDifferentWrongChoicesAndTheRestTwo() {
        // Act & Assert
        for question in QuizBank.all {
            switch question.format {
            case .choice:
                let distinct = Set(question.choices).count == question.choices.count
                #expect(
                    distinct && question.choices.count >= 4, "\(question.id): \(question.choices)")
            case .trueFalse:
                #expect(Set(question.choices) == ["True", "False"], "\(question.id)")
            case .either(let first, let second):
                #expect(Set(question.choices) == [first, second], "\(question.id)")
            }
        }
    }

    /// A question that asks which of two things it heard takes the answer
    /// in its own words: "Higher", not "True".
    @Test(arguments: [
        ("ear.direction.up.2", "Is the second note higher or lower?", "Higher", "Lower"),
        ("ear.direction.down.4", "Is the second note higher or lower?", "Lower", "Higher"),
        ("ear.same.0", "Are the two notes the same or different?", "Same", "Different"),
        ("ear.same.1", "Are the two notes the same or different?", "Different", "Same"),
        ("ear.majorMinor.minor", "Is this chord major or minor?", "Minor", "Major"),
        ("ear.majorMinor.major.broken", "Is this chord major or minor?", "Major", "Minor"),
        ("ear.scaleMood.major", "Is this scale major or minor?", "Major", "Minor"),
        ("ear.scaleMood.minor.down", "Is this scale major or minor?", "Minor", "Major"),
    ])
    func aQuestionOfTwoAnswersTakesThemInItsOwnWords(
        id: String, prompt: String, answer: String, other: String
    ) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.prompt == prompt)
        #expect(question.choices == [answer, other])
    }

    /// Major or minor comes up as often as when it was four true-or-false
    /// claims: each chord and scale is heard two ways, never twice alike.
    @Test(arguments: ["ear.majorMinor.", "ear.scaleMood."])
    func majorOrMinorIsHeardFourWays(prefix: String) {
        // Act
        let questions = QuizBank.all.filter { $0.id.hasPrefix(prefix) }

        // Assert
        #expect(questions.count == 4)
        #expect(Set(questions.map(\.presentation)).count == 4)
    }

    /// A scale heard coming down is explained by its third counted up
    /// from home, not by the third note heard, its sixth.
    @Test(arguments: [
        (
            "ear.scaleMood.major.down",
            "It was the major scale: the third note up from home is 4 half steps (4 frets) above it, bright like a major chord."
        ),
        (
            "ear.scaleMood.minor",
            "It was the natural minor scale: the third note up from home is only 3 half steps (3 frets) above it, darker."
        ),
    ])
    func aScalesMoodIsExplainedByItsThirdUpFromHome(id: String, explanation: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.explanation == explanation)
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
        (
            "ear.direction.up.4",
            "The second note went up 4 half steps (4 frets). Hum both notes: your voice goes up with them."
        ),
        (
            "ear.direction.down.2",
            "The second note went down 2 half steps (2 frets). Hum both notes: your voice goes down with them."
        ),
        ("ear.same.1", "The second note was 1 half step (1 fret) higher."),
        (
            "ear.majorMinor.minor",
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
        ("chords.notes.E", "E\u{00A0}G♯\u{00A0}B is E major: "),
        ("chords.notes.Am", "A\u{00A0}C\u{00A0}E is A minor: "),
        ("chords.spell.C", "C major stacks "),
    ])
    func whyNamesAMajorOrMinorChordInFull(id: String, opening: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.explanation.hasPrefix(opening), "\(question.explanation)")
    }

    /// Every interval in a recipe is counted, the fifth too: "(7)"
    /// alone left a beginner to guess what 7 counts.
    @Test(arguments: [
        (
            "chords.notes.D",
            "D\u{00A0}F♯\u{00A0}A is D major: a major third (4 half steps) and a perfect fifth (7 half steps) above D."
        ),
        (
            "chords.notes.Bdim",
            "B\u{00A0}D\u{00A0}F is Bdim: a minor third (3 half steps) and a flat fifth (6 half steps) above B."
        ),
    ])
    func aRecipeCountsEveryIntervalInHalfSteps(id: String, explanation: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.explanation == explanation)
    }

    /// No recipe names an interval without its count: m7♭5's third and
    /// seventh, a sus chord's fifth and add9's ninth were left out.
    @Test func everyRecipeCountsEachIntervalItNames() throws {
        // Arrange: an interval named, not followed by its count
        let uncountedInterval =
            /\b(a|the|major|minor|perfect|flat) (second|third|fourth|fifth|sixth|seventh|ninth)\b(?! \(\d+ half steps)/
        let recipes = QuizBank.all.filter { $0.id.hasPrefix("chords.notes.") }.map(\.explanation)

        // Act: what takes the third's place isn't an interval of its own
        let uncounted = recipes.filter {
            $0.replacing("in place of the third", with: "").contains(uncountedInterval)
        }

        // Assert
        #expect(uncounted.isEmpty, "\(uncounted.prefix(4))")
    }

    /// The other chord the same notes make is spelled with this chord's
    /// own notes: D♭sus4's G♭, not F♯.
    @Test(arguments: [
        ("chords.notes.D♭sus4", " The same notes make G♭sus2 when G♭ is lowest."),
        ("chords.notes.F♯sus2", " The same notes make C♯sus4 when C♯ is lowest."),
        ("chords.notes.F♯6", " The same notes make D♯m7 when D♯ is lowest."),
    ])
    func theSameNotesNameTheOtherChordAsTheyAreSpelled(id: String, ending: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.explanation.hasSuffix(ending), "\(question.explanation)")
    }

    @Test func aSlashChordsBassIsSpelledAsItsNameSpellsIt() throws {
        // Act
        let question = try #require(
            QuizBank.all.first { $0.prompt == "What chord is this?" && $0.answer == "D/F♯" })

        // Assert
        #expect(
            question.explanation.hasSuffix("with F♯ in the bass: D/F♯."), "\(question.explanation)")
    }

    /// The neck names its strings, so an open string is asked by its
    /// number, as the flash card asks it, with no neck to read it from.
    @Test(arguments: [
        ("fretboard.note.6-0", "Which note is the open 6th string (the thickest)?"),
        ("fretboard.note.3-0", "Which note is the open 3rd string?"),
    ])
    func anOpenStringIsAskedWithoutGivingItsNote(id: String, prompt: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.prompt == prompt)
        #expect(question.presentation == .text)
    }

    @Test func aMajorThirdFallingSoundsLikeAMajorChordsThirdFallingToItsRoot() throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == "ear.down.4" })

        // Assert
        #expect(
            question.explanation
                == "Major third going down: 4 half steps (4 frets), a bright drop, like a major chord's third falling to its root."
        )
    }

    @Test func aShapesWhyNamesItsChordInFull() throws {
        // Act: the open E, a box or dots
        let shape = try #require(
            QuizBank.all.first { $0.prompt == "What chord is this?" && $0.answer == "E" })

        // Assert
        #expect(
            shape.explanation.contains(
                "Those are the notes of E major (E\u{00A0}G♯\u{00A0}B), with E lowest."),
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

    /// A beginner may not know the major scale's notes, so a relative
    /// minor's why counts up to its 6th.
    @Test(arguments: [
        (
            "circle.relativeMinor.F",
            "A relative minor shares its major key's notes and starts on its 6th: count up F major, F G A B♭ C D, and the 6th is D, so D minor."
        ),
        (
            "circle.isRelative.C.E",
            "C major's relative minor starts on its 6th: count up C major, C D E F G A, and the 6th is A, so A minor. E minor is the relative minor of G major."
        ),
    ])
    func aRelativeMinorsWhyCountsUpToTheSixth(id: String, explanation: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.explanation == explanation)
    }

    /// A fourth is heard on every guitar's two lowest open strings.
    @Test func aFourthGoingUpIsTheOpenLowEToTheOpenA() throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == "ear.up.5" })

        // Assert
        #expect(question.explanation.contains("the open low E to the open A"))
    }

    /// A missed major-or-minor chord is played both ways on its root, the
    /// contrast a teacher plays, for the ear to learn the difference.
    @Test(arguments: ["ear.majorMinor.major", "ear.majorMinor.minor.broken"])
    func aMajorOrMinorChordMissedCanBeHeardBothWays(id: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        let contrast = try #require(question.contrast)
        #expect(contrast.title == "Hear Major, Then Minor")
        #expect(contrast.sound == .chords([[0, 4, 7], [0, 3, 7]]))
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
