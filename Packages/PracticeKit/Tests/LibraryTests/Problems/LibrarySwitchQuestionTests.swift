import Library
import Testing

/// What choosing another library asks before the switch, which starts
/// the other library's notice afresh (``LeavingQuestion``): what it ends
/// first, then what would be lost once it has.
struct LibrarySwitchQuestionTests {
    private static let notSaved = "If you choose another library now, the change is lost."
    private static let session = "your practice session"
    private static let take = "the take being recorded along with Song A"
    /// What was accepted before the switch ended what it ends: nothing
    /// lost.
    private static let nothing = LeavingQuestion(
        .choosingAnotherLibrary, goingOn: [session], everythingElseIsSaved: true)

    @Test func nothingGoingOnAndEverythingSavedAsksNothing() {
        // Arrange
        let question = LeavingQuestion(.choosingAnotherLibrary, everythingElseIsSaved: true)

        // Act
        let needsAsking = question.needsAsking

        // Assert
        #expect(!needsAsking)
    }

    @Test func aSessionUnderWayIsAskedAboutBeforeItEnds() {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, goingOn: [Self.session], everythingElseIsSaved: true)

        // Act
        let titles = question.choices.map(\.title)

        // Assert: Return chooses, as nothing is lost; Escape stays
        #expect(question.title == "Choose another library now?")
        #expect(question.text == "Your practice session ends here, saved as if you stopped it.")
        #expect(titles == ["Choose Library", "Cancel"])
        #expect(question.escapeChoice?.answer == .stay)
        #expect(question.choices.allSatisfy { !$0.isDestructive })
    }

    @Test func aSaveThatFailedIsAskedFirstWithWhatTheSwitchAlsoEnds() {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, notSaved: Self.notSaved, goingOn: [Self.session, Self.take],
            everythingElseIsSaved: true)

        // Act
        let titles = question.choices.map(\.title)

        // Assert
        #expect(question.title == "Some changes couldn't be saved")
        #expect(
            question.text
                == "\(Self.notSaved)\n\nChoosing another library also ends your practice "
                + "session and the take being recorded along with Song A, saved as if you "
                + "stopped them.")
        #expect(titles == ["Try Again", "Choose Anyway", "Cancel"])
        #expect(question.choices.filter(\.isDestructive).map(\.title) == ["Choose Anyway"])
    }

    @Test func onceWhatItEndsHasEndedStayingIsntOffered() {
        // Arrange: the take's save failed as it ended
        let question = LeavingQuestion(
            .choosingAnotherLibrary, notSaved: Self.notSaved, everythingElseIsSaved: true,
            phase: .afterEnding(accepted: Self.nothing))

        // Act
        let titles = question.choices.map(\.title)

        // Assert
        #expect(titles == ["Try Again", "Choose Anyway"])
        #expect(question.escapeChoice == nil)
    }

    @Test func aTakeStillBeingSavedIsWaitedFor() {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, isSavingATake: true, everythingElseIsSaved: true,
            phase: .afterEnding(accepted: Self.nothing))

        // Act
        let answers = question.choices.map(\.answer)

        // Assert
        #expect(question.title == "A take is still being saved")
        #expect(
            question.text
                == "If you choose another library now and it can't be saved, you won't be told.")
        #expect(answers == [.tryAgain, .leave])
        #expect(question.choices.map(\.title) == ["Wait", "Choose Anyway"])
    }

    @Test func aChangeKeptOnlyUntilItsSongIsLeftKeepsReturnForStaying() {
        // Arrange
        let kept = "Your change to Song A's chords is kept only until you leave Song A."
        let question = LeavingQuestion(
            .choosingAnotherLibrary, keptUntilLeft: kept, goingOn: [Self.session],
            everythingElseIsSaved: true)

        // Act
        let titles = question.choices.map(\.title)

        // Assert
        #expect(titles == ["Cancel", "Choose Anyway"])
        #expect(question.escapeChoice?.title == "Cancel")
    }

    /// What the person accepted losing before the switch ended what it
    /// ends isn't asked about again, as Quit doesn't.
    @Test func aLossAcceptedBeforeTheSwitchEndedThingsIsntAskedAgain() {
        // Arrange
        let accepted = LeavingQuestion(
            .choosingAnotherLibrary, notSaved: Self.notSaved, goingOn: [Self.session],
            everythingElseIsSaved: true)

        // Act
        let again = LeavingQuestion(
            .choosingAnotherLibrary, notSaved: Self.notSaved, everythingElseIsSaved: true,
            phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(accepted.needsAsking)
        #expect(!again.needsAsking)
    }
}
