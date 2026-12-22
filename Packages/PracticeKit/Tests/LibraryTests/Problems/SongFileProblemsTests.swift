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
                + "still in the song's folder. Click Show in Finder and check that you can open "
                + "the file it selects. If your library is on an external drive, check that the "
                + "drive is connected. Then click Try Again.")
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

    @Test func aDamagedSongFileIsSaidOnceWithWhatToDo() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.readSongFile("Song A's sections", file: Self.sections) {
            throw SongFile.Failure.damaged(setAside: "sections.damaged.json")
        }

        // Assert: nothing to try again; where it is kept is in the help
        #expect(
            problems.message
                == "Couldn't read Song A's sections, so they start empty. Mark them again in "
                + "the song.")
        #expect(problems.help == "Song A's damaged file is kept as sections.damaged.json.")
        #expect(!problems.canTryAgain)
    }

    @Test func aSongsDamagedFilesAreSaidTogether() {
        // Arrange
        let problems = LibraryProblems()

        // Act: two of the song's files were damaged
        problems.readSongFile("Song A's sections", file: Self.sections) {
            throw SongFile.Failure.damaged(setAside: "sections.damaged.json")
        }
        problems.readSongFile("Song A's chords", file: Self.file("chords.json")) {
            throw SongFile.Failure.damaged(setAside: "chords.damaged.json")
        }

        // Assert: one sentence for the song, and neither name lost
        #expect(
            problems.message
                == "Couldn't read Song A's sections and chords, so they start empty. Mark them "
                + "again in the song.")
        #expect(
            problems.help
                == "Song A's damaged files are kept as sections.damaged.json and "
                + "chords.damaged.json.")
    }

    @Test func eachSongsDamagedFilesAreSaidInASentenceOfTheirOwn() {
        // Arrange
        let problems = LibraryProblems()

        // Act: Song A's sections, then Song B's key
        problems.readSongFile("Song A's sections", file: Self.sections) {
            throw SongFile.Failure.damaged(setAside: "sections.damaged.json")
        }
        problems.readSongFile(
            "Song B's key name", file: URL(filePath: "/Users/sam/Music/PracticeKit/Song B/key.json")
        ) {
            throw SongFile.Failure.damaged(setAside: "key.damaged.json")
        }

        // Assert
        #expect(
            problems.message
                == "Couldn't read Song A's sections, so they start empty. Mark them again in "
                + "the song. Couldn't read Song B's key name, so it starts empty. Set it again in "
                + "the song.")
        #expect(
            problems.help
                == "Song A's damaged file is kept as sections.damaged.json. Song B's damaged "
                + "file is kept as key.damaged.json.")
    }

    @Test(arguments: [
        ("mix, speed and key setting", "so they start empty. Set them again in the song."),
        ("tab part", "so it starts empty. Choose it again in the song."),
        ("takes", "so they start empty."),
    ])
    func aDamagedFileSaysWhatToDoForWhatItHeld(part: String, said: String) {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.noteDamaged("Song A's \(part)", keptAs: "file.damaged.json", in: Self.file(""))

        // Assert
        #expect(problems.message == "Couldn't read Song A's \(part), \(said)")
    }

    @Test func aDamagedSongFileSetAsideIsShownInFinder() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.readSongFile("the song's sections", file: Self.sections) {
            throw SongFile.Failure.damaged(setAside: "sections.damaged.json")
        }

        // Assert: where it was kept, beside the file it was
        #expect(problems.toShowInFinder == [Self.file("sections.damaged.json")])
    }

    @Test func everyDamagedFileSetAsideIsShownInFinder() {
        // Arrange
        let problems = LibraryProblems()

        // Act: one read where its failure is said later, one damaged on saving
        problems.songFileFailed(
            "the song's sections", file: Self.sections,
            SongFile.Failure.damaged(setAside: "sections.damaged.json")
        ) {}
        problems.noteDamaged(
            "the song's takes", keptAs: "takes.damaged.json", in: Self.file(""))

        // Assert
        #expect(
            problems.toShowInFinder == [
                Self.file("sections.damaged.json"), Self.file("takes.damaged.json"),
            ])
    }

    @Test func aDamagedFileSetAsideOutsideAReadIsSaid() {
        // Arrange
        let problems = LibraryProblems()

        // Act: saving a take found its list damaged, set it aside and went on
        problems.noteDamaged("Song A's takes", keptAs: "takes.damaged.json")

        // Assert
        #expect(problems.message == "Couldn't read Song A's takes, so they start empty.")
        #expect(problems.help == "Song A's damaged file is kept as takes.damaged.json.")
        #expect(!problems.canTryAgain)
    }

    /// The library's record of the people who were removed, damaged, is
    /// one record begun anew, with nothing to do again in a song: what it
    /// costs is said, as nobody knows the record is there.
    @Test func aDamagedListOfPeopleRemovedIsSaidAsOne() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.notePeopleRemovedDamaged(
            keptAs: "removed-people.damaged.json", in: Self.file(".practicekit"))

        // Assert
        #expect(
            problems.message
                == "Couldn't read PracticeKit's record of the people removed before, so any of "
                + "their takes still in your songs won't be deleted.")
        #expect(problems.help == "The damaged file is kept as removed-people.damaged.json.")
        #expect(
            problems.toShowInFinder == [
                Self.file(".practicekit").appending(path: "removed-people.damaged.json")
            ])
    }

    @Test func dismissingAFailureSaysAFileSetAsideBehindIt() {
        // Arrange: a save failed, and a damaged file was set aside meanwhile
        let problems = LibraryProblems()
        problems.attempt(.notSaved("the song's sections")) { throw DiskFull() }
        problems.noteDamaged("the song's takes", keptAs: "takes.damaged.json")

        // Act
        problems.dismiss()

        // Assert: the file set aside, never said, is said now
        #expect(problems.message == "Couldn't read the song's takes, so they start empty.")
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
        #expect(problems.help == "The song's damaged file is kept as practice.damaged.json.")
        #expect(!problems.canTryAgain)
    }
}
