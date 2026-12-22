import Foundation
import Library
import Testing

/// What failed in the journal, as it closes on a failed save and opens
/// again: work that went through it holds the journal that closed, which
/// never does another, so its failures go, and what failed with the files
/// beside a song stays.
@MainActor
struct JournalProblemsTests {
    /// What a journal that closed throws, as the journal's own failures
    /// stand for here.
    private struct JournalClosed: Error {}
    private struct DiskFull: Error {}

    private static let speed = URL(filePath: "/Library/Songs/Harbor Road/practice.json")

    /// Problems that tell the journal's failures by ``JournalClosed``.
    private static func problems() -> LibraryProblems {
        LibraryProblems { $0 is JournalClosed }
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
}
