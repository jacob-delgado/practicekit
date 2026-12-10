import Foundation
import Library
import Testing

/// Reading a song's own files through the window's notice: one that
/// can't be read is tried again; one damaged is set aside and named.
@MainActor
struct SongFileProblemsTests {
    private struct DiskFull: Error {}

    private static func file(_ name: String) -> URL {
        URL(filePath: "/Users/sam/Music/PracticeKit/Song A/\(name)")
    }

    private static let sections = file("sections.json")
    private static let settings = file("practice.json")

    @Test func aSongFileThatCantBeReadIsSaidToTryAgain() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.readSongFile("the song's sections", file: Self.sections) {
            throw SongFile.Failure.unreadable
        }

        // Assert
        #expect(
            problems.message
                == "Couldn't read the song's sections. Check that your Mac has free space and "
                + "your library's drive is connected, then try again.")
        #expect(problems.canTryAgain)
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

    @Test func aSaveOverASongFileThatCouldntBeReadIsRefusedAndSaid() {
        // Arrange: the sections couldn't be read
        let problems = LibraryProblems()
        problems.readSongFile("Song A's sections", file: Self.sections) {
            throw SongFile.Failure.unreadable
        }
        var saved = false

        // Act
        let worked = problems.attempt(.notSaved("Song A's sections", of: Self.sections)) {
            saved = true
        }

        // Assert: what's in the file is kept, and why the change wasn't
        #expect(!saved && !worked)
        #expect(problems.isUnread(Self.sections))
        #expect(
            problems.message
                == "Didn't save Song A's sections: its file couldn't be read, and saving now "
                + "would replace what's in it. Try again to read it, then make your change again.")
    }

    @Test func aSaveOverAnotherFileOfTheSongRuns() {
        // Arrange: the sections couldn't be read
        let problems = LibraryProblems()
        problems.readSongFile("Song A's sections", file: Self.sections) {
            throw SongFile.Failure.unreadable
        }
        var saved = false

        // Act
        problems.attempt(.notSaved("Song A's mix and speed", of: Self.settings)) { saved = true }

        // Assert
        #expect(saved)
        #expect(!problems.isUnread(Self.settings))
    }

    @Test func aSongFileReadOnTryingAgainCanBeSavedOverButNotWithTheRefusedChange() {
        // Arrange: the drive was away as the sections were read and a
        // change saved, then back
        let problems = LibraryProblems()
        var isAway = true
        problems.readSongFile("Song A's sections", file: Self.sections) {
            if isAway { throw SongFile.Failure.unreadable }
        }
        var saves = 0
        problems.attempt(.notSaved("Song A's sections", of: Self.sections)) { saves += 1 }
        isAway = false

        // Act
        problems.tryAgain()
        problems.attempt(.notSaved("Song A's sections", of: Self.sections)) { saves += 1 }

        // Assert: read, then only the change made since saved
        #expect(problems.message == nil)
        #expect(saves == 1)
    }

    @Test func aDamagedSongFileSetAsideCanBeSavedOver() {
        // Arrange
        let problems = LibraryProblems()
        problems.readSongFile("Song A's sections", file: Self.sections) {
            throw SongFile.Failure.damaged(setAside: "sections.damaged.json")
        }
        var saved = false

        // Act
        problems.attempt(.notSaved("Song A's sections", of: Self.sections)) { saved = true }

        // Assert
        #expect(saved)
    }

    @Test func aSongFileReadElsewhereSinceCanBeSavedOver() {
        // Arrange: the sections couldn't be read, then could, as the song
        // opened again
        let problems = LibraryProblems()
        problems.songFileFailed(
            "Song A's sections", file: Self.sections, SongFile.Failure.unreadable
        ) {}
        problems.noteRead(Self.sections)
        var saved = false

        // Act
        problems.attempt(.notSaved("Song A's sections", of: Self.sections)) { saved = true }

        // Assert
        #expect(saved)
    }
}
