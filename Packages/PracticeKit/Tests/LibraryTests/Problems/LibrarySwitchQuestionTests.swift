import Foundation
import Library
import Testing

/// What choosing another library asks before the switch, which starts
/// the other library's notice afresh (``LeavingQuestion``): what it ends
/// first, then what would be lost once it has.
struct LibrarySwitchQuestionTests {
    private static let notSaved = LeavingQuestion.Lost(
        "If you choose another library now, the change is lost.", ids: [UUID()])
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
                == "\(Self.notSaved.said)\n\nChoosing another library also ends your practice "
                + "session and the take being recorded along with Song A, saved as if you "
                + "stopped them.\n\nEverything else is saved.")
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

    /// One take or several, counted in the title and named in the text.
    @Test(arguments: [
        (1, "A take is still being saved", "it"),
        (2, "2 takes are still being saved", "they"),
    ])
    func takesStillBeingSavedAreWaitedFor(count: Int, title: String, they: String) {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, takesSaving: Set((0..<count).map { _ in UUID() }),
            everythingElseIsSaved: true, phase: .afterEnding(accepted: Self.nothing))

        // Act
        let answers = question.choices.map(\.answer)

        // Assert
        #expect(question.title == title)
        #expect(
            question.text
                == "If you choose another library now and \(they) can't be saved, you won't be "
                + "told.\n\nEverything else is saved.")
        #expect(answers == [.tryAgain, .leave])
        #expect(question.choices.map(\.title) == ["Wait", "Choose Anyway"])
    }

    /// Before the switch ends what it ends, a take still being saved is
    /// asked about with Cancel beside Wait, as quitting asks: it goes back
    /// to the library, the take still saving, and Escape chooses it.
    @Test func aTakeStillBeingSavedBeforeTheSwitchEndsThingsCanBeCanceled() {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, takesSaving: [UUID()], goingOn: [Self.session],
            everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(choices.map(\.title) == ["Wait", "Choose Anyway", "Cancel"])
        #expect(choices.map(\.answer) == [.tryAgain, .leave, .stay])
        #expect(question.escapeChoice?.title == "Cancel")
    }

    /// Takes waiting for the practice history stay waiting as another
    /// library is chosen, as the app keeps them, not the library's
    /// window: nothing to ask.
    @Test func takesWaitingForThePracticeHistoryArentAskedAbout() {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, takesWaiting: [UUID()], everythingElseIsSaved: true)

        // Act & Assert
        #expect(!question.needsAsking)
    }

    @Test func aChangeKeptOnlyUntilItsSongIsLeftKeepsReturnForStaying() {
        // Arrange
        let kept = LeavingQuestion.Lost(
            "Your change to Song A's chords is kept only until you leave Song A.",
            ids: [UUID()])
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

    /// A save the switch couldn't try as its drive didn't answer, tried
    /// once the switch ended things and failing again, is the loss the
    /// person accepted, said "Still", with everything else saved: not
    /// asked about again.
    @Test func aLossTriedAgainAfterTheSwitchEndedThingsIsntAskedAgain() {
        // Arrange
        let lost = "save Song A's speed. If you choose another library now, the change is lost."
        let speed = UUID()
        let accepted = LeavingQuestion(
            .choosingAnotherLibrary,
            notSaved: LeavingQuestion.Lost("Couldn't \(lost)", ids: [speed]),
            goingOn: [Self.session], everythingElseIsSaved: false)

        // Act
        let again = LeavingQuestion(
            .choosingAnotherLibrary,
            notSaved: LeavingQuestion.Lost("Still couldn't \(lost)", ids: [speed]),
            everythingElseIsSaved: true, phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(!again.needsAsking)
    }

    /// The switch rebuilds every window for the other library, which
    /// stops the songs importing into this one: asked about as Quit asks.
    @Test func songsStillImportingAreAskedAboutWithKeepImportingFirst() {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, songsImporting: ["Song One"], everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.needsAsking)
        #expect(question.title == "1 song is still importing")
        #expect(
            question.text
                == "If you choose another library now, Song One stops, and you'll need to "
                + "import it again.\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Keep Importing", "Choose Anyway"])
        #expect(question.escapeChoice?.answer == .stay)
    }

    /// The switch rebuilds the window an export runs in, which stops it:
    /// asked about first, Keep Exporting the choice Return and Escape make.
    @Test func anExportRunningIsAskedWithKeepExportingFirst() {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, export: .running, everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert: what it made stays, and exporting again goes on from it
        #expect(question.needsAsking)
        #expect(question.title == "Practice mixes are still being made")
        #expect(
            question.text
                == "If you choose another library now, the export stops. The mixes made so far "
                + "are kept, and exporting again goes on from them.\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Keep Exporting", "Choose Anyway"])
        #expect(question.escapeChoice?.title == "Keep Exporting")
    }

    @Test func songsWaitingAndAnExportAreAskedAboutAfterWhatTheSwitchEnds() {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, songsWaiting: ["Song Three"], export: .running,
            goingOn: [Self.session], everythingElseIsSaved: true)

        // Act
        let text = question.text

        // Assert
        #expect(question.title == "1 song is waiting to import")
        #expect(
            text
                == "Song Three is waiting for the instrument separator. If you choose another "
                + "library now, you'll need to import it again.\n\nPractice mixes are still "
                + "being made. If you choose another library now, the export stops. The mixes "
                + "made so far are kept, and exporting again goes on from them.\n\nChoosing "
                + "another library also ends your practice session, saved as if you stopped "
                + "it.\n\nEverything else is saved.")
        #expect(question.choices.map(\.title) == ["Cancel", "Choose Anyway"])
    }

    /// An export already stopping finishes the mix in hand as its window
    /// goes, so choosing another library loses nothing of it, and asks
    /// only about what it ends.
    @Test(arguments: [[String](), [session]])
    func anExportStoppingIsntAskedAbout(goingOn: [String]) {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, export: .stopping, goingOn: goingOn,
            everythingElseIsSaved: true)

        // Act
        let needsAsking = question.needsAsking

        // Assert
        #expect(needsAsking == !goingOn.isEmpty)
        #expect(!question.text.contains("export"))
        #expect(!question.choices.map(\.title).contains("Choose Anyway"))
    }

    /// A reply this Mac couldn't keep stays in its window as the library
    /// changes, so it isn't lost; but it isn't saved either.
    @Test func aReplyNotKeptLeavesEverythingElseUnsaid() {
        // Arrange
        let question = LeavingQuestion(
            .choosingAnotherLibrary, notSaved: Self.notSaved,
            replies: [
                LeavingQuestion.Lost(
                    "Your reply to Ana's report was sent, but this Mac couldn't keep its copy.",
                    ids: [UUID()])
            ],
            everythingElseIsSaved: true)

        // Act
        let text = question.text

        // Assert
        #expect(text == Self.notSaved.said)
    }
}
