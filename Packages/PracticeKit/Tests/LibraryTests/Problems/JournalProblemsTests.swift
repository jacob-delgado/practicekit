import Foundation
import Library
import Testing

/// What failed in the journal, as it closes on a failed save and opens
/// again: work that went through it holds the journal that closed, which
/// never does another, so its failures go, and what failed with the files
/// beside a song stays, until tried again it fails in a journal: the one
/// it holds, which closed.
@MainActor
struct JournalProblemsTests {
    /// What a journal that closed throws, as the journal's own failures
    /// stand for here.
    private struct JournalClosed: Error {}
    /// What the journal throws for a change it refused as invalid.
    private struct RefusedAsInvalid: Error {}
    private struct DiskFull: Error {}

    private static let speed = URL(filePath: "/Library/Songs/Harbor Road/practice.json")

    /// A refused change said as `couldnt`, what couldn't be done, names
    /// it: in every window, and after another failure's Try Again,
    /// "this change" would point at nothing, or at the Try Again.
    private static func refused(_ couldnt: String) -> String {
        "\(couldnt), and trying again won't help. Everything saved before it is safe."
    }

    /// Problems that tell the journal's failures by ``JournalClosed`` and
    /// ``RefusedAsInvalid``.
    private static func problems() -> LibraryProblems {
        LibraryProblems { error in
            switch error {
            case is JournalClosed: .other
            case is RefusedAsInvalid: .refusedAsInvalid
            default: nil
            }
        }
    }

    @Test func aSaveThatFailedInTheJournalGoesAsItCloses() {
        // Arrange
        let problems = Self.problems()
        var tries = 0
        problems.attempt(.notSaved("Harbor Road's sections")) {
            tries += 1
            throw JournalClosed()
        }

        // Act
        problems.journalClosed()

        // Assert: nothing said, tried again or asked about at Quit
        #expect(problems.message == nil)
        #expect(!problems.canTryAgain)
        #expect(problems.saveBeforeLeaving())
        #expect(problems.lost(by: .quitting) == nil)
        #expect(tries == 1)
    }

    @Test func aSaveBesideTheSongStaysAsTheJournalCloses() {
        // Arrange
        let problems = Self.problems()
        problems.attempt(.notSaved("speed", ofSong: "Harbor Road", subject: Self.speed)) {
            throw DiskFull()
        }
        problems.attempt(.notSaved("your goal")) { throw JournalClosed() }

        // Act
        problems.journalClosed()

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save Harbor Road's speed. ") == true)
        #expect(problems.canTryAgain)
        #expect(problems.wouldLoseSaves)
    }

    /// A read is the journal's whatever it threw: what couldn't be read
    /// is said as read from the journal.
    @Test func aReadGoesAsTheJournalCloses() {
        // Arrange
        let problems = Self.problems()
        problems.attempt(.notRead("today's goals")) { throw DiskFull() }

        // Act
        problems.journalClosed()

        // Assert
        #expect(problems.message == nil)
    }

    /// Put away, a save is still kept for Quit; the journal's goes all
    /// the same.
    @Test func aSavePutAwayGoesAsTheJournalCloses() {
        // Arrange
        let problems = Self.problems()
        problems.attempt(.notSaved("your goal")) { throw JournalClosed() }
        problems.dismiss()

        // Act
        problems.journalClosed()

        // Assert
        #expect(!problems.wouldLoseSaves)
    }

    /// Work that ends once the journal has closed, before it opens again,
    /// fails in it, and the journal screen already says a change was lost.
    @Test func whatFailsInTheJournalWhileItIsClosedIsNotKept() {
        // Arrange
        let problems = Self.problems()
        problems.journalClosed()

        // Act
        let worked = problems.attempt(.notSaved("your rep")) { throw JournalClosed() }

        // Assert
        #expect(!worked)
        #expect(problems.message == nil)
        #expect(!problems.wouldLoseSaves)
    }

    @Test func whatFailsInTheJournalOpenedAgainIsSaid() {
        // Arrange
        let problems = Self.problems()
        problems.journalClosed()
        problems.journalOpened()

        // Act
        problems.attempt(.notSaved("your rep")) { throw JournalClosed() }

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save your rep. ") == true)
        #expect(problems.canTryAgain)
    }

    /// Another journal opened, as for another library, and the one before
    /// is never written again.
    @Test func aJournalOpenedForgetsWhatFailedInTheOneBefore() {
        // Arrange
        let problems = Self.problems()
        problems.attempt(.notSaved("your goal")) { throw JournalClosed() }

        // Act
        problems.journalOpened()

        // Assert
        #expect(problems.message == nil)
        #expect(!problems.wouldLoseSaves)
    }

    /// A tab adopted on a full disk: its file is written first, so the
    /// failure isn't the journal's and stays as the journal closes. Tried
    /// again once another journal opened, its work writes the file, then
    /// reaches the journal it was given, which closed.
    @Test func aSaveThatFailedBeforeTheJournalButWritesToItGoesWhenTriedInTheNext() {
        // Arrange
        let problems = Self.problems()
        var isFirst = true
        problems.attempt(.notSaved("Harbor Road's tab")) {
            if isFirst {
                isFirst = false
                throw DiskFull()
            }
            throw JournalClosed()
        }
        problems.journalClosed()
        problems.journalOpened()

        // Act
        problems.tryAgain()

        // Assert: nothing left that only the closed journal could do
        #expect(problems.message == nil)
        #expect(!problems.wouldLoseSaves)
    }

    /// A journal write whose own fetch threw something not the journal's
    /// before the journal closed.
    @Test func aJournalWriteThatThrewAnotherErrorGoesWhenTriedInTheNext() {
        // Arrange
        let problems = Self.problems()
        var isFirst = true
        problems.attempt(.notSaved("your goal")) {
            if isFirst {
                isFirst = false
                throw DiskFull()
            }
            throw JournalClosed()
        }
        problems.journalClosed()
        problems.journalOpened()

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.message == nil)
        #expect(!problems.wouldLoseSaves)
    }

    /// Tried again in the next journal, a save beside the song that fails
    /// beside it again is still said: only the journal that closed is out
    /// of reach.
    @Test func aSaveBesideTheSongTriedInTheNextJournalIsStillSaid() {
        // Arrange
        let problems = Self.problems()
        problems.attempt(.notSaved("speed", ofSong: "Harbor Road", subject: Self.speed)) {
            throw DiskFull()
        }
        problems.journalClosed()
        problems.journalOpened()

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.message?.hasPrefix("Still couldn't save Harbor Road's speed. ") == true)
        #expect(problems.wouldLoseSaves)
    }

    /// A screen opened on the subject again in the next journal saves
    /// with work of its own, made with that journal: what the journal
    /// refuses of it is said.
    @Test func aWaitingSaveRedoneByAScreenOfTheNextJournalIsSaidWhenRefused() {
        // Arrange
        let problems = Self.problems()
        problems.attempt(
            .notSaved("speed", ofSong: "Harbor Road", subject: Self.speed), keeping: 0.75
        ) { throw DiskFull() }
        problems.journalClosed()
        problems.journalOpened()

        // Act
        problems.redoWaitingSave(of: Self.speed, keeping: 0.75) { throw RefusedAsInvalid() }

        // Assert: never "Still", as nothing tries it again
        #expect(problems.message == Self.refused("Couldn't save Harbor Road's speed"))
    }

    /// A read Try Again began anew on a screen of the journal that closed
    /// isn't the read of the journal opened again, whose failure is new.
    @Test func aReadBegunAgainBeforeTheJournalClosedIsNotTheNextOnes() {
        // Arrange: a read that failed, begun again by Try Again
        let problems = Self.problems()
        let unread: @MainActor () throws -> Int = { throw DiskFull() }
        _ = problems.read(.notRead("your songs' keys"), readAgain: {}, unread)
        problems.tryAgain()
        problems.journalClosed()
        problems.journalOpened()

        // Act: the new journal's screen reads
        _ = problems.read(.notRead("your songs' keys"), readAgain: {}, unread)

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't read your songs' keys ") == true)
    }

    /// A change the journal refused as invalid, which it would refuse
    /// again: nothing can do it, and the journal carries on.
    @Test func aChangeRefusedAsInvalidIsSaidWithoutTryAgain() {
        // Arrange
        let problems = Self.problems()

        // Act
        let worked = problems.attempt(.notSaved("your goal")) { throw RefusedAsInvalid() }

        // Assert
        #expect(!worked)
        #expect(problems.message == Self.refused("Couldn't save your goal"))
        #expect(!problems.canTryAgain)
        #expect(problems.canDismiss)
        #expect(problems.toShowInFinder.isEmpty)
    }

    /// Work the person didn't do, refused, is named as what it was: a
    /// removal the journal left unfinished.
    @Test func aDeletionRefusedAsInvalidIsNamed() {
        // Arrange
        let problems = Self.problems()

        // Act
        problems.attempt(.notDeleted(fromJournal: "the practice of people who were removed")) {
            throw RefusedAsInvalid()
        }

        // Assert
        #expect(
            problems.message
                == Self.refused("Couldn't delete the practice of people who were removed"))
    }

    @Test func quitAsksNothingOfAChangeRefusedAsInvalid() {
        // Arrange
        let problems = Self.problems()
        var tries = 0
        problems.attempt(.notSaved("your goal")) {
            tries += 1
            throw RefusedAsInvalid()
        }

        // Act
        let nothingLost = problems.saveBeforeLeaving()

        // Assert
        #expect(nothingLost)
        #expect(!problems.wouldLoseSaves)
        #expect(problems.lost(by: .quitting) == nil)
        #expect(tries == 1)
    }

    /// The failed save is said first, as Try Again makes it; the refused
    /// change once nothing else is.
    @Test func tryAgainRedoesOnlyTheSaveThatFailedBesideARefusedChange() {
        // Arrange
        let problems = Self.problems()
        var refusedTries = 0
        var diskFull = true

        // Act: a change refused, then a save that failed
        problems.attempt(.notSaved("your goal")) {
            refusedTries += 1
            throw RefusedAsInvalid()
        }
        problems.attempt(.notSaved("your rep")) { if diskFull { throw DiskFull() } }

        // Assert: the save that failed said, with Try Again
        #expect(problems.message?.hasPrefix("Couldn't save your rep. ") == true)
        #expect(problems.canTryAgain)

        // Act: Try Again, the disk freed
        diskFull = false
        problems.tryAgain()

        // Assert: the refused change said by name, so it doesn't read as
        // the Try Again that worked, never tried again
        #expect(problems.message == Self.refused("Couldn't save your goal"))
        #expect(!problems.canTryAgain)
        #expect(refusedTries == 1)
    }

    /// A refusal after a save that failed leaves the failed save named,
    /// with its Try Again: the notice never says "trying again won't
    /// help" beside a Try Again that would.
    @Test func aRefusalAfterAFailedSaveLeavesTheFailedSaveNamed() {
        // Arrange
        let problems = Self.problems()
        problems.attempt(.notSaved("your rep")) { throw DiskFull() }

        // Act
        problems.attempt(.notSaved("your goal")) { throw RefusedAsInvalid() }

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save your rep. ") == true)
        #expect(problems.canTryAgain)
    }

    /// A refusal outranks work the library does again on its own as it
    /// next opens, as any change of the person's does: they learn their
    /// change wasn't kept, with no Try Again beside "trying again won't
    /// help". Dismiss puts the tidy away too; the library's next opening
    /// does it.
    @Test func aRefusalBesideATidyIsNamedWithoutTryAgain() {
        // Arrange: the session left open couldn't be ended
        let problems = Self.problems()
        problems.attempt(.notTidied("the session left open when PracticeKit last quit")) {
            throw DiskFull()
        }

        // Act
        problems.attempt(.notSaved("your goal")) { throw RefusedAsInvalid() }

        // Assert
        #expect(problems.message == Self.refused("Couldn't save your goal"))
        #expect(!problems.canTryAgain)
    }

    /// Dismiss puts away what the notice named, and never a refusal it
    /// didn't: nothing else tells the person their change wasn't kept.
    @Test func dismissLeavesARefusalNotYetNamedToBeSaid() {
        // Arrange: a refusal behind a save that failed, which is named
        let problems = Self.problems()
        problems.attempt(.notSaved("your goal")) { throw RefusedAsInvalid() }
        problems.attempt(.notSaved("your rep")) { throw DiskFull() }

        // Act: Dismiss
        problems.dismiss()

        // Assert: the refusal said, the failed save put away for Quit
        #expect(problems.message == Self.refused("Couldn't save your goal"))
        #expect(problems.wouldLoseSaves)

        // Act: Dismiss again
        problems.dismiss()

        // Assert: nothing said
        #expect(problems.message == nil)
    }

    @Test func dismissForgetsAChangeRefusedAsInvalid() {
        // Arrange
        let problems = Self.problems()
        problems.attempt(.notSaved("your goal")) { throw RefusedAsInvalid() }

        // Act
        problems.dismiss()

        // Assert
        #expect(problems.message == nil)
        #expect(!problems.wouldLoseSaves)
    }

    /// A screen opened on a subject whose change was refused shows what
    /// was saved, as nothing waits to save over it.
    @Test func aChangeRefusedAsInvalidIsNoSaveWaiting() {
        // Arrange
        let problems = Self.problems()

        // Act
        problems.attempt(
            .notSaved("speed", ofSong: "Harbor Road", subject: Self.speed), keeping: 0.75
        ) { throw RefusedAsInvalid() }

        // Assert
        #expect(!problems.isSaveWaiting(of: Self.speed))
        #expect(problems.unsaved(of: Self.speed) == nil)
    }
}
