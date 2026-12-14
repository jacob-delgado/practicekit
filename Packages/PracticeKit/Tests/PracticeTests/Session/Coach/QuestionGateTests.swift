import Foundation
import Practice
import Testing

/// A question about a review's run takes an answer only once it has
/// shown for a moment.
struct QuestionGateTests {
    private static let asked = Date(timeIntervalSinceReferenceDate: 1_000)
    /// Seconds just past the delay, as a moment read after it is.
    private static let pastTheDelay = QuestionGate.delay + 0.01

    @Test func aQuestionJustShownTakesNoAnswer() {
        // Arrange
        let gate = QuestionGate.opening(askedAt: Self.asked)

        // Act
        let takes = gate.takesAnswers(at: Self.asked + 0.3)

        // Assert
        #expect(!takes)
    }

    @Test func aQuestionShownPastTheDelayTakesAnswersBeforeItOpens() {
        // Arrange: no one has opened it yet
        let gate = QuestionGate.opening(askedAt: Self.asked)

        // Act
        let takes = gate.takesAnswers(at: Self.asked + Self.pastTheDelay)

        // Assert
        #expect(takes)
    }

    @Test func aQuestionOpensOnceItHasShownPastTheDelay() {
        // Arrange
        let gate = QuestionGate.opening(askedAt: Self.asked)

        // Act
        let early = gate.opened(at: Self.asked + 0.3)
        let opened = gate.opened(at: Self.asked + Self.pastTheDelay)

        // Assert
        #expect(early == gate)
        #expect(opened == .open)
        #expect(opened.takesAnswers(at: Self.asked + Self.pastTheDelay))
    }

    @Test(arguments: [QuestionGate.noQuestion, .open])
    func onlyAQuestionStillOpeningIsOpened(_ gate: QuestionGate) {
        // Act
        let opened = gate.opened(at: Self.asked)

        // Assert
        #expect(opened == gate)
    }

    @Test func withNoQuestionAKeyIsTaken() {
        // Arrange
        let gate = QuestionGate.noQuestion

        // Act
        let takes = gate.takesAnswers(at: Self.asked)

        // Assert
        #expect(takes)
    }
}
