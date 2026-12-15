import Foundation
import Library
import Testing

/// What a song works out as it opens, saved beside it (sections
/// suggested, its tuning from the library's transpose.txt): never over
/// the person's, whenever it is saved, and never asked about on leaving,
/// as the song's next opening works it out again.
@MainActor
struct SongFileTidyTests {
    private struct Failure: Error {}

    private static let sections = URL(filePath: "/Users/sam/Music/PracticeKit/Song A/sections.json")
    private static let tuning = URL(filePath: "/Users/sam/Music/PracticeKit/Song A/transpose.txt")

    private let problems = LibraryProblems()

    /// A screen that read `file`, `what` of the song, finding nothing.
    private func reads(
        _ what: String = "Song A's sections", file: URL = Self.sections
    ) -> SongFileReads {
        let reads = SongFileReads(problems: problems)
        reads.read(what, file: file) {}
        return reads
    }

    /// Sections saved since the song opened without them, by another
    /// window or Try Again, aren't saved over with suggestions.
    @Test func aTidyIsntSavedOverTheFileSavedSinceTheSongOpened() throws {
        // Arrange: another window saves the sections after this one read
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "sections.json")
        let reads = reads(file: file)
        try folder.write("[]", at: "sections.json")
        var saved = false

        // Act
        let tidied = reads.tidy("sections", ofSong: "Song A", file: file) { saved = true }

        // Assert
        #expect(!tidied && !saved)
    }

    /// The person's sections whose save waits for Try Again aren't
    /// saved over with suggestions, whose save would stand in for theirs.
    @Test func aTidyIsntSavedOverTheChangeWaitingForTryAgain() {
        // Arrange
        let reads = reads()
        reads.save("sections", ofSong: "Song A", file: Self.sections) { throw Failure() }
        var saved = false

        // Act
        let tidied = reads.tidy("sections", ofSong: "Song A", file: Self.sections) {
            saved = true
        }

        // Assert
        #expect(!tidied && !saved)
    }

    /// A file that couldn't be read holds what the screen doesn't show,
    /// so nothing is saved over it.
    @Test func aTidyIsntSavedOverAFileThatCouldntBeRead() {
        // Arrange
        let reads = SongFileReads(problems: problems)
        reads.read("Song A's sections", file: Self.sections) { throw SongFile.Failure.unreadable }
        var saved = false

        // Act
        let tidied = reads.tidy("sections", ofSong: "Song A", file: Self.sections) {
            saved = true
        }

        // Assert
        #expect(!tidied && !saved)
    }

    /// A tidy that fails is said, but leaving doesn't ask about it: the
    /// person made no change, and the next opening works it out again.
    @Test func aTidyThatFailedIsntAskedAboutOnLeaving() {
        // Arrange
        let reads = reads()

        // Act
        reads.tidy("sections", ofSong: "Song A", file: Self.sections) { throw Failure() }

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save Song A's sections.") == true)
        #expect(problems.message?.hasSuffix("the next time you open the song.") == true)
        #expect(problems.lost(by: .quitting) == nil)
    }

    /// The person's own save of the file, which writes all it shows,
    /// stands in for a tidy that failed, so Try Again never writes the
    /// suggestions over theirs.
    @Test func theSongsOwnSaveStandsInForATidyThatFailed() {
        // Arrange
        let reads = reads()
        var tidies = 0
        reads.tidy("sections", ofSong: "Song A", file: Self.sections) {
            tidies += 1
            throw Failure()
        }

        // Act
        reads.save("sections", ofSong: "Song A", file: Self.sections) {}
        problems.tryAgain()

        // Assert
        #expect(problems.message == nil)
        #expect(tidies == 1)
    }

    /// A tidy tried again isn't saved over the file another window saved
    /// meanwhile.
    @Test func aTidyTriedAgainIsntSavedOverTheFileSavedSince() throws {
        // Arrange: the tidy failed, then another window saved the file
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "sections.json")
        let reads = reads(file: file)
        var tidies = 0
        reads.tidy("sections", ofSong: "Song A", file: file) {
            tidies += 1
            throw Failure()
        }
        try folder.write("[]", at: "sections.json")

        // Act
        problems.tryAgain()

        // Assert
        #expect(tidies == 1)
        #expect(problems.message == nil)
    }

    /// Try Again tries the person's waiting save before the song's own
    /// work, and takes each out of the notice only as it tries it, so
    /// work tried again in the same pass never finds the person's save
    /// gone and writes over it.
    @Test func tryAgainNeverTidiesOverThePersonsSaveItHasYetToTry() {
        // Arrange: work that tidies, failed before it could, then the
        // person's save of the same file
        let reads = reads()
        var isTriedAgain = false
        var tidies = 0
        problems.attempt(.couldNot("set Song A's sections from the old rules", of: "rules")) {
            guard isTriedAgain else {
                isTriedAgain = true
                throw Failure()
            }
            reads.tidy("sections", ofSong: "Song A", file: Self.sections) { tidies += 1 }
        }
        reads.save("sections", ofSong: "Song A", file: Self.sections) { throw Failure() }

        // Act
        problems.tryAgain()

        // Assert: not tidied, and the person's save still asked about
        #expect(tidies == 0)
        #expect(problems.lost(by: .quitting) != nil)
    }

    /// A song's own work that failed doesn't take the notice from the
    /// person's failed saves, which Quit asks about: theirs are said.
    @Test func aTidyThatFailsAfterThePersonsSaveDoesntHideIt() {
        // Arrange
        let reads = reads()
        problems.attempt(.notSaved("your goal")) { throw Failure() }
        var tidies = 0

        // Act
        reads.tidy("sections", ofSong: "Song A", file: Self.sections) {
            tidies += 1
            throw Failure()
        }

        // Assert
        #expect(tidies == 1)
        #expect(problems.message?.hasPrefix("Couldn't save your goal.") == true)
    }

    /// A song's own work that failed never takes the notice from a newer
    /// failure that isn't one: a song file that couldn't be read is still
    /// named, and shown in Finder.
    @Test func aTidyThatFailsDoesntHideANewerRead() {
        // Arrange: the person's goal, then the song's sections, failed
        problems.attempt(.notSaved("your goal")) { throw Failure() }
        let unread = SongFileReads(problems: problems)
        unread.read("Song A's sections", file: Self.sections) { throw Failure() }
        unread.sayUnread()
        var tidies = 0

        // Act
        reads("Song A's tuning", file: Self.tuning).tidy(
            "tuning", ofSong: "Song A", file: Self.tuning
        ) {
            tidies += 1
            throw Failure()
        }

        // Assert
        #expect(tidies == 1)
        #expect(problems.message?.hasPrefix("Couldn't read Song A's sections") == true)
        #expect(problems.toShowInFinder == [Self.sections])
    }

    /// A song's own work that failed never takes the notice from a save
    /// of the person's that saved only part of its work.
    @Test func aTidyThatFailsDoesntHideWorkSavedInPart() {
        // Arrange
        problems.attempt(.notSaved("Song A's tempo", of: "Song A")) {
            throw LibraryProblems.PartlySaved(
                saved: "Song A's new tempo", notDone: "move the runs played at its old tempo")
        }
        var tidies = 0

        // Act
        reads().tidy("sections", ofSong: "Song A", file: Self.sections) {
            tidies += 1
            throw Failure()
        }

        // Assert
        #expect(tidies == 1)
        #expect(problems.message?.hasPrefix("Saved Song A's new tempo, but couldn't") == true)
    }
}
