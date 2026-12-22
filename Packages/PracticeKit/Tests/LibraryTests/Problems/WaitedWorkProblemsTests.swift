import Foundation
import Library
import Testing

/// Work that waits on reading done away from the main actor (a window's
/// list of songs), said as work done at once is. Try Again begins it anew
/// through its caller, so a newer read always wins over the retry.
@MainActor
struct WaitedWorkProblemsTests {
    private struct DriveGone: Error {}

    /// A window's list of songs, read through `problems`: each read fails
    /// while `fails` says so, and Try Again begins a read as the window
    /// does, never running the read that failed.
    @MainActor
    private final class Reader {
        let problems: LibraryProblems
        var fails = true
        private(set) var reads = 0
        private(set) var begunAgain = 0
        private(set) var latest: Task<Bool, Never>?

        init(problems: LibraryProblems) {
            self.problems = problems
        }

        func read() {
            latest = Task { await attemptRead() }
        }

        private func attemptRead() async -> Bool {
            await problems.attempt(.songsNotListed(by: "the window"), beginAgain: beginAgain) {
                await Task.yield()
                reads += 1
                if fails { throw DriveGone() }
            }
        }

        private func beginAgain() {
            begunAgain += 1
            read()
        }

        func finished() async -> Bool {
            await latest?.value ?? false
        }
    }

    @Test func waitedWorkThatFailsIsSaid() async {
        // Arrange
        let reader = Reader(problems: LibraryProblems())

        // Act
        reader.read()
        let worked = await reader.finished()

        // Assert
        #expect(!worked)
        #expect(reader.problems.message?.hasPrefix("Couldn't list your songs.") == true)
        #expect(reader.problems.canTryAgain)
    }

    @Test func tryingAgainBeginsTheWorkAnewThroughItsCaller() async {
        // Arrange
        let reader = Reader(problems: LibraryProblems())
        reader.read()
        _ = await reader.finished()

        // Act
        reader.problems.tryAgain()
        _ = await reader.finished()

        // Assert: begun by the caller, as a newer read would be, which
        // its caller gives the older up for
        #expect(reader.begunAgain == 1)
        #expect(reader.reads == 2)
    }

    @Test func workBegunAgainThatStillFailsSaysSo() async {
        // Arrange
        let reader = Reader(problems: LibraryProblems())
        reader.read()
        _ = await reader.finished()

        // Act
        reader.problems.tryAgain()
        _ = await reader.finished()

        // Assert
        #expect(reader.problems.message?.hasPrefix("Still couldn't list your songs.") == true)
    }

    @Test func workBegunAgainThatWorksIsSaidNoMore() async {
        // Arrange: the drive is back
        let reader = Reader(problems: LibraryProblems())
        reader.read()
        _ = await reader.finished()
        reader.fails = false

        // Act
        reader.problems.tryAgain()
        let worked = await reader.finished()

        // Assert
        #expect(worked)
        #expect(reader.problems.message == nil)
        #expect(!reader.problems.canTryAgain)
    }

    @Test func aNewerAttemptAfterTryingAgainIsntSaidAsStill() async {
        // Arrange: tried again, still failing, then read anew later
        let reader = Reader(problems: LibraryProblems())
        reader.read()
        _ = await reader.finished()
        reader.problems.tryAgain()
        _ = await reader.finished()

        // Act
        reader.read()
        _ = await reader.finished()

        // Assert
        #expect(reader.problems.message?.hasPrefix("Couldn't list your songs.") == true)
    }

    /// A screen's sections, read through `problems` into what it shows:
    /// each read fails while `fails` says so, and Try Again reads them
    /// again into the screen, as it read them.
    @MainActor
    private final class Screen {
        let problems: LibraryProblems
        var fails = true
        private(set) var shown: [String] = []

        init(problems: LibraryProblems) {
            self.problems = problems
        }

        func read() {
            let readAgain: @MainActor () -> Void = { [weak self] in self?.read() }
            let read = problems.read(.notRead("your songs' sections"), readAgain: readAgain) {
                if fails { throw DriveGone() }
                return ["Verse", "Chorus"]
            }
            shown = read ?? []
        }
    }

    @Test func aReadThatFailsIsSaidAndReadsNothing() {
        // Arrange
        let screen = Screen(problems: LibraryProblems())

        // Act
        screen.read()

        // Assert
        #expect(screen.shown.isEmpty)
        #expect(
            screen.problems.message?.hasPrefix(
                "Couldn't read your songs' sections from your practice history.") == true)
        #expect(screen.problems.canTryAgain)
    }

    @Test func tryingAReadAgainFillsTheScreen() {
        // Arrange: read once the drive is back
        let screen = Screen(problems: LibraryProblems())
        screen.read()
        screen.fails = false

        // Act
        screen.problems.tryAgain()

        // Assert
        #expect(screen.shown == ["Verse", "Chorus"])
        #expect(screen.problems.message == nil)
    }

    @Test func aReadTriedAgainThatStillFailsSaysSo() {
        // Arrange
        let screen = Screen(problems: LibraryProblems())
        screen.read()

        // Act
        screen.problems.tryAgain()

        // Assert
        #expect(
            screen.problems.message?.hasPrefix(
                "Still couldn't read your songs' sections from your practice history.") == true)
    }
}
