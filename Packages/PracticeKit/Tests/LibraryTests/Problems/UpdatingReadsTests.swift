import Foundation
import Library
import Testing

/// A page's read while the journal updates what it derives from a
/// person's history: it waits for the update, as its page does, so
/// nothing is said, and Try Again has nothing to redo. The page reads
/// again as it shows once more. Work that saves is said.
@MainActor
struct UpdatingReadsTests {
    /// What the journal throws for a read of what it derives while it
    /// updates it.
    private struct Updating: Error {}
    private struct DiskFull: Error {}

    /// Problems that tell the journal's update by ``Updating``.
    private static func problems() -> LibraryProblems {
        LibraryProblems { $0 is Updating ? .updating : nil }
    }

    @Test func aReadWhileTheJournalUpdatesWaitsUnsaid() {
        // Arrange
        let problems = Self.problems()

        // Act
        let worked = problems.attempt(.notRead("today's goals and your week")) {
            throw Updating()
        }

        // Assert
        #expect(!worked)
        #expect(problems.message == nil)
        #expect(!problems.canTryAgain)
    }

    /// Read again while the journal updates, as Try Again's work reads
    /// every page again, a page that couldn't be read before now waits:
    /// what was said of the read before goes, and nothing takes its
    /// place.
    @Test func aReadThatWaitsForTheUpdateSaysNoMoreOfItsEarlierFailure() {
        // Arrange
        let problems = Self.problems()
        problems.attempt(.notRead("your progress")) { throw DiskFull() }

        // Act
        let read: Int? = problems.read(
            .notRead("your progress"), readAgain: {}, { throw Updating() })

        // Assert
        #expect(read == nil)
        #expect(problems.message == nil)
        #expect(!problems.canTryAgain)
    }

    /// A read in parts, as Progress's, waits as well.
    @Test func aReadInPartsWhileTheJournalUpdatesWaitsUnsaid() async {
        // Arrange
        let problems = Self.problems()

        // Act
        let worked = await problems.attempt(
            .notRead("your progress"), beginAgain: {},
            {
                await Task.yield()
                throw Updating()
            })

        // Assert
        #expect(!worked)
        #expect(problems.message == nil)
    }

    /// Work that saves isn't a read that waits: it meets the update, so
    /// what it would have kept is said, with Try Again.
    @Test func aSaveThatMeetsTheUpdateIsStillSaid() {
        // Arrange
        let problems = Self.problems()

        // Act
        let worked = problems.attempt(.notSaved("your goal")) { throw Updating() }

        // Assert
        #expect(!worked)
        #expect(problems.message != nil)
        #expect(problems.canTryAgain)
    }
}
