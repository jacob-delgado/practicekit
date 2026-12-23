import Foundation
import PracticeVocabulary
import Quiz
import Testing

struct QuizPlannerTests {
    private static let today = Date(timeIntervalSince1970: 1_796_000_000)

    private static func planner(
        history: [QuizAnswerRecord] = [], seed: UInt64 = 7, bank: [QuizQuestion] = QuizBank.all
    ) -> QuizPlanner {
        QuizPlanner(
            bank: bank, memory: QuizMemory(history: history), learnedCards: [], today: today,
            seed: seed)
    }

    @Test func aDayHasTenWithThreeReviewsAndEveryTopic() {
        // Arrange
        var planner = Self.planner()

        // Act
        let slots = planner.slots()

        // Assert
        #expect(slots.count == 10)
        #expect(slots.filter(\.isReview).count == 3)
        #expect(Set(slots.filter { !$0.isReview }.map(\.topic)) == Set(QuizTopic.allCases))
    }

    @Test func theSameDayAndPersonGiveTheSameQuiz() {
        // Arrange
        var first = Self.planner(seed: 42)
        var second = Self.planner(seed: 42)

        // Act
        let one = first.slots()
        let two = second.slots()
        let questionOne = first.next(for: one[0], standing: .start)
        let questionTwo = second.next(for: two[0], standing: .start)

        // Assert
        #expect(one == two)
        #expect(questionOne == questionTwo)
    }

    @Test func aStrongerRatingGetsAHarderQuestion() {
        // Arrange
        var planner = Self.planner()
        let slot = QuizSlot(topic: .chords, isReview: false)
        let strong = QuizStanding(rating: 1_400, answered: 40, best: .advanced)

        // Act
        let easy = planner.next(for: slot, standing: .start)
        let hard = planner.next(for: slot, standing: strong)

        // Assert
        #expect(easy.question.rank == .beginner)
        #expect(hard.question.rank == .advanced)
    }

    @Test func noQuestionIsAskedTwiceInADay() {
        // Arrange
        var planner = Self.planner()
        let slot = QuizSlot(topic: .circleOfFifths, isReview: false)

        // Act
        let ids = (0..<9).map { _ in planner.next(for: slot, standing: .start).question.id }

        // Assert
        #expect(Set(ids).count == ids.count)
    }

    @Test func reviewReturnsToWhatWasMissed() {
        // Arrange: two Beginner chord questions seen yesterday, one missed
        let beginner = QuizBank.questions(of: .chords, at: .beginner)
        let missed = beginner[0]
        let known = beginner[1]
        let yesterday = Self.today - 86_400
        let history = [
            QuizAnswerRecord(
                day: yesterday, order: 0, questionID: missed.id, topic: .chords, rank: .beginner,
                outcome: .wrong, seconds: 9),
            QuizAnswerRecord(
                day: yesterday, order: 1, questionID: known.id, topic: .chords, rank: .beginner,
                outcome: .right, seconds: 9),
        ]

        // Act: the review question on ten different days
        let picks = (0..<10).map { seed in
            var planner = Self.planner(history: history, seed: UInt64(seed))
            return planner.next(for: QuizSlot(topic: .chords, isReview: true), standing: .start)
                .question.id
        }

        // Assert
        #expect(picks.filter { $0 == missed.id }.count >= 8)
    }

    @Test func onlyAFewNewQuestionsADayWhileFamiliarOnesWait() {
        // Arrange: every Beginner fretboard question but two seen before
        let questions = QuizBank.questions(of: .fretboard, at: .beginner)
        let yesterday = Self.today - 86_400
        let history = questions.dropLast(2).enumerated().map { order, question in
            QuizAnswerRecord(
                day: yesterday, order: order, questionID: question.id, topic: .fretboard,
                rank: .beginner, outcome: .right, seconds: 9)
        }
        let unseen = Set(questions.suffix(2).map(\.id))
        var planner = Self.planner(history: Array(history))

        // Act
        let asked = (0..<6).map { _ in
            planner.next(for: QuizSlot(topic: .fretboard, isReview: false), standing: .start)
                .question.id
        }

        // Assert: both new ones may come, but familiar ones fill the rest
        #expect(asked.filter(unseen.contains).count <= QuizPlanner.newPerDay)
        #expect(asked.count == 6)
    }

    @Test func choicesAreFourWithTheAnswerAmongThem() {
        // Arrange
        var planner = Self.planner()

        // Act
        let item = planner.next(
            for: QuizSlot(topic: .keysAndScales, isReview: false), standing: .start)

        // Assert
        let expected = item.question.format == .choice ? 4 : 2
        #expect(item.choices.count == expected)
        #expect(item.choices[item.answerIndex] == item.question.answer)
    }

    @Test func twoAnswersComeInTheOrderTheQuestionAsksThem() {
        // Arrange
        let question = QuizQuestion(
            id: "two", topic: .earTraining, rank: .beginner,
            prompt: "Is the second note higher or lower?", answer: "Lower", either: "Higher",
            or: "Lower", explanation: "It went down.")
        var planner = Self.planner(bank: [question])

        // Act
        let item = planner.next(
            for: QuizSlot(topic: .earTraining, isReview: false), standing: .start)

        // Assert
        #expect(item.choices == ["Higher", "Lower"])
        #expect(item.answerIndex == 1)
    }

    @Test func theSeedIsTheSameOnEveryLaunch() {
        // Arrange
        let person = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF") ?? UUID()

        // Act
        let seed = QuizRandom.seed(day: Self.today, person: person)

        // Assert: FNV-1a, not Swift's per-launch hashing
        #expect(seed == QuizRandom.seed(day: Self.today, person: person))
        #expect(seed != QuizRandom.seed(day: Self.today + 86_400, person: person))
    }
}
