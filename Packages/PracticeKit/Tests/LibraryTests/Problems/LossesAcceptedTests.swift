import Foundation
import Library
import Synchronization
import Testing

/// What the person accepted losing, as leaving asks again once it has
/// ended what it ends (``LeavingQuestion/Phase``), from the library's own
/// failed saves: each is known as itself through every try, so one said
/// again "Still", or saved since, isn't asked about again, and one that
/// failed anew is, however it is named.
@MainActor
struct LossesAcceptedTests {
    private struct Failure: Error {}

    private let problems = LibraryProblems()

    /// What quitting asks now, as it asks before it ends things, or after,
    /// once the person accepted `accepted`.
    private func question(after accepted: LeavingQuestion? = nil) -> LeavingQuestion {
        LeavingQuestion(
            .quitting, notSaved: problems.lost(by: .quitting), everythingElseIsSaved: true,
            phase: accepted.map { .afterEnding(accepted: $0) } ?? .beforeEnding)
    }

    /// A second take of a song lost as quitting ended it is asked about,
    /// though it is named as the first, whose loss was accepted: counted,
    /// so it never reads as the first.
    @Test func aSecondTakeLostAfterTheFirstWasAcceptedIsAsked() {
        // Arrange: the first take's loss accepted
        let take = LibraryProblems.Problem.notSaved(
            "your take recorded along with Song A",
            several: "of your takes recorded along with Song A", naming: "Song A")
        problems.say(take, failedWith: Failure()) { throw Failure() }
        _ = problems.saveBeforeLeaving()
        let accepted = question()

        // Act: quitting ends the second, which can't be saved either
        problems.say(take, failedWith: Failure()) { throw Failure() }
        _ = problems.saveBeforeLeaving()
        let again = question(after: accepted)

        // Assert: asked, saying there are two now
        #expect(accepted.needsAsking)
        #expect(again.needsAsking)
        #expect(
            again.notSaved?.said.hasPrefix(
                "Still couldn't save 2 of your takes recorded along with Song A.") == true)
    }

    /// A loss accepted, tried again as quitting ended things and said
    /// "Still", is the same loss: not asked about again.
    @Test func aLossSaidStillAfterItWasAcceptedIsntAskedAgain() {
        // Arrange
        problems.attempt(.notSaved("your take recorded along with Song A")) { throw Failure() }
        let accepted = question()

        // Act
        _ = problems.saveBeforeLeaving()
        let again = question(after: accepted)

        // Assert
        #expect(again.notSaved?.said.hasPrefix("Still couldn't") == true)
        #expect(!again.needsAsking)
    }

    /// One of two losses accepted, saved as quitting tried it again, isn't
    /// asked about again, though both are named alike.
    @Test func oneOfTwoAcceptedLossesSavingIsntAskedAgain() {
        // Arrange: two takes of a song lost, accepted
        let take = LibraryProblems.Problem.notSaved("your take recorded along with Song A")
        let isFull = Mutex(true)
        problems.say(take, failedWith: Failure()) { throw Failure() }
        problems.say(take, failedWith: Failure()) {
            if isFull.withLock({ $0 }) { throw Failure() }
        }
        let accepted = question()

        // Act: the second saves once tried again
        isFull.withLock { $0 = false }
        _ = problems.saveBeforeLeaving()
        let again = question(after: accepted)

        // Assert
        #expect(again.notSaved != nil)
        #expect(!again.needsAsking)
    }

    /// A take quitting ended, still being saved past the wait, is asked
    /// about, though one accepted is still being saved too: counted, so
    /// it never reads as the first.
    @Test func aSecondTakeStillBeingSavedAfterTheFirstWasAcceptedIsAsked() {
        // Arrange: the first take accepted while it was still being saved
        let (first, second) = (UUID(), UUID())
        let accepted = LeavingQuestion(.quitting, takesSaving: [first], everythingElseIsSaved: true)

        // Act: quitting ends the second, and both are still being saved
        let again = LeavingQuestion(
            .quitting, takesSaving: [first, second], everythingElseIsSaved: true,
            phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(again.needsAsking)
        #expect(again.title == "2 takes are still being saved")
        #expect(again.text == "If you quit now, they're lost.\n\nEverything else is saved.")
    }

    /// A take quitting ended, still being saved once the one accepted is
    /// saved, is asked about as another.
    @Test func anotherTakeStillBeingSavedAfterOneWasAcceptedIsAskedAboutAsAnother() {
        // Arrange
        let accepted = LeavingQuestion(
            .quitting, takesSaving: [UUID()], everythingElseIsSaved: true)

        // Act: the first saved, the second, quitting ended, still saving
        let again = LeavingQuestion(
            .quitting, takesSaving: [UUID()], everythingElseIsSaved: true,
            phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(again.needsAsking)
        #expect(again.title == "Another take is still being saved")
    }

    /// A take accepted while it was still being saved, whose save then
    /// failed, is the same loss: not asked about again.
    @Test func aTakeAcceptedWhileBeingSavedThatThenFailedIsntAskedAgain() {
        // Arrange
        let take = UUID()
        let accepted = LeavingQuestion(.quitting, takesSaving: [take], everythingElseIsSaved: true)

        // Act: its save fails, and is tried again
        problems.say(
            .notSaved("your take recorded along with Song A"), as: take, failedWith: Failure()
        ) { throw Failure() }
        _ = problems.saveBeforeLeaving()
        let again = question(after: accepted)

        // Assert
        #expect(again.notSaved != nil)
        #expect(!again.needsAsking)
    }
}
