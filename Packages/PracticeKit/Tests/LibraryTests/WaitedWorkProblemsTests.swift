import Foundation
import Library
import Testing

/// Work that waits on reading done away from the main actor (a window's
/// list of songs), said and tried again as work done at once is.
@MainActor
struct WaitedWorkProblemsTests {
    private struct DriveGone: Error {}

    @Test func waitedWorkThatFailsIsSaid() async {
        // Arrange
        let problems = LibraryProblems()

        // Act
        let worked = await problems.attempt(.songsNotListed(by: "the window")) {
            await Task.yield()
            throw DriveGone()
        }

        // Assert
        #expect(!worked)
        #expect(problems.message?.hasPrefix("Couldn't list your songs.") == true)
        #expect(problems.canTryAgain)
    }

    @Test func tryingAgainWaitsOnTheWorkAgainAndSaysItStillFails() async {
        // Arrange: a read that fails each time, saying when it runs
        let problems = LibraryProblems()
        let (runs, run) = AsyncStream.makeStream(of: Void.self)
        await problems.attempt(.songsNotListed(by: "the window")) {
            await Task.yield()
            run.yield()
            throw DriveGone()
        }
        var iterator = runs.makeAsyncIterator()
        await iterator.next()

        // Act
        problems.tryAgain()
        await iterator.next()

        // Assert
        #expect(problems.message?.hasPrefix("Still couldn't list your songs.") == true)
    }

    @Test func tryingAgainClearsWaitedWorkThatThenWorks() async {
        // Arrange: a read that fails once, then works
        let problems = LibraryProblems()
        let (runs, run) = AsyncStream.makeStream(of: Void.self)
        var failures = 1
        await problems.attempt(.songsNotListed(by: "the window")) {
            await Task.yield()
            defer { run.yield() }
            if failures > 0 {
                failures -= 1
                throw DriveGone()
            }
        }
        var iterator = runs.makeAsyncIterator()
        await iterator.next()

        // Act
        problems.tryAgain()
        await iterator.next()

        // Assert
        #expect(problems.message == nil)
        #expect(!problems.canTryAgain)
    }
}
