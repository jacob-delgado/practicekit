import Foundation
import Library
import Testing

/// Reading a song's own files through the window's notice: one that
/// can't be read is tried again; one damaged is set aside and named.
/// What a screen keeps of its reads is ``SongFileReadsTests``'.
@MainActor
struct SongFileProblemsTests {
    private struct DiskFull: Error {}

    private static func file(_ name: String) -> URL {
        URL(filePath: "/Users/sam/Music/PracticeKit/Song A/\(name)")
    }

    private static let sections = file("sections.json")
    private static let settings = file("practice.json")

    @Test func aSongFileThatCantBeReadToChangeIsSaidToTryAgain() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.readSongFile("the song's sections", file: Self.sections) {
            throw SongFile.Failure.unreadable
        }

        // Assert: the change waits for Try Again
        #expect(
            problems.message
                == "Couldn't read the song's sections to save a change to it; what was saved is "
                + "still in the song's folder. Check that your library's drive is connected and "
                + "that you can open the file in Finder, then click Try Again.")
        #expect(problems.canTryAgain)
        #expect(problems.toShowInFinder == [Self.sections])
    }

    @Test func aSongFileReadOnTryingAgainStopsBeingSaid() {
        // Arrange: the drive was away, then back
        let problems = LibraryProblems()
        var isAway = true
        problems.readSongFile("the song's sections", file: Self.sections) {
            if isAway { throw SongFile.Failure.unreadable }
        }
        isAway = false

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.message == nil)
    }

    @Test func aDamagedSongFileIsSaidOnceWithWhereItWasKept() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.readSongFile("the song's sections", file: Self.sections) {
            throw SongFile.Failure.damaged(setAside: "sections.damaged.json")
        }

        // Assert: nothing to try again; it is kept, not lost
        #expect(
            problems.message
                == "Couldn't read the song's sections: its file was damaged, so that part starts "
                + "empty. The damaged file is kept beside the song as sections.damaged.json.")
        #expect(!problems.canTryAgain)
    }

    @Test func everyDamagedSongFileSetAsideIsNamed() {
        // Arrange
        let problems = LibraryProblems()

        // Act: two of the song's files were damaged
        problems.readSongFile("the song's sections", file: Self.sections) {
            throw SongFile.Failure.damaged(setAside: "sections.damaged.json")
        }
        problems.readSongFile("the song's mix and speed", file: Self.settings) {
            throw SongFile.Failure.damaged(setAside: "practice.damaged.json")
        }

        // Assert: neither name is lost
        #expect(problems.message?.contains("as sections.damaged.json.") == true)
        #expect(problems.message?.contains("as practice.damaged.json.") == true)
    }

    @Test func aDamagedFileSetAsideOutsideAReadIsSaid() {
        // Arrange
        let problems = LibraryProblems()

        // Act: saving a take found its list damaged, set it aside and went on
        problems.noteDamaged("the song's takes", keptAs: "takes.damaged.json")

        // Assert
        #expect(
            problems.message
                == "Couldn't read the song's takes: its file was damaged, so that part starts "
                + "empty. The damaged file is kept beside the song as takes.damaged.json.")
        #expect(!problems.canTryAgain)
    }

    @Test func dismissingAFailureSaysAFileSetAsideBehindIt() {
        // Arrange: a save failed, and a damaged file was set aside meanwhile
        let problems = LibraryProblems()
        problems.attempt(.notSaved("the song's sections")) { throw DiskFull() }
        problems.noteDamaged("the song's takes", keptAs: "takes.damaged.json")

        // Act
        problems.dismiss()

        // Assert: the file set aside, never said, is said now
        #expect(problems.message?.hasSuffix("as takes.damaged.json.") == true)
    }

    @Test func aDamagedSongFileSaidIsDismissed() {
        // Arrange
        let problems = LibraryProblems()
        problems.readSongFile("the song's key", file: Self.file("key.json")) {
            throw SongFile.Failure.damaged(setAside: "key.damaged.json")
        }

        // Act
        problems.dismiss()

        // Assert
        #expect(problems.message == nil)
    }

    @Test func aSongFileReadThatFailedAlreadyIsSaidAndTriedAgain() {
        // Arrange: a read made as the screen was set up failed
        let problems = LibraryProblems()
        var retried = false
        problems.songFileFailed(
            "the song's mix and speed", file: Self.settings, SongFile.Failure.unreadable
        ) {
            retried = true
        }

        // Act
        problems.tryAgain()

        // Assert
        #expect(retried)
        #expect(problems.message == nil)
    }

    @Test func aSongFileSetAsideAlreadyIsSaidWithoutTryingAgain() {
        // Act
        let problems = LibraryProblems()
        problems.songFileFailed(
            "the song's mix and speed", file: Self.settings,
            SongFile.Failure.damaged(setAside: "practice.damaged.json")
        ) {}

        // Assert
        #expect(problems.message?.hasSuffix("as practice.damaged.json.") == true)
        #expect(!problems.canTryAgain)
    }
}
