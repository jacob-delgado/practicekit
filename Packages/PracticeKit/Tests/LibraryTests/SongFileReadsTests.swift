import Foundation
import Library
import Observation
import Synchronization
import Testing

/// A screen's reads of a song's files: one it couldn't read is never saved
/// over, and Try Again reads it again, however the person got there.
@MainActor
struct SongFileReadsTests {
    private static let sections = URL(filePath: "/Users/sam/Music/PracticeKit/Song A/sections.json")
    private static let settings = URL(filePath: "/Users/sam/Music/PracticeKit/Song A/practice.json")

    /// A screen whose sections couldn't be read until `isAway` is false.
    private final class Drive {
        var isAway = true
    }

    private static func unreadSections(
        _ problems: LibraryProblems, drive: Drive = Drive()
    ) -> SongFileReads {
        let reads = SongFileReads(problems: problems)
        reads.read("Song A's sections", file: sections) {
            if drive.isAway { throw SongFile.Failure.unreadable }
        }
        return reads
    }

    @Test func aFileThatCouldntBeReadIsSaidOnceTheScreenSaysSo() {
        // Arrange
        let problems = LibraryProblems()
        let reads = Self.unreadSections(problems)
        #expect(problems.message == nil)

        // Act
        reads.sayUnread()

        // Assert
        #expect(
            problems.message
                == "Couldn't read Song A's sections, so what was saved isn't shown; it's still in "
                + "the song's folder. Click Show in Finder and check that you can open the file "
                + "it selects. If your library is on an external drive, check that the drive is "
                + "connected. Then click Try Again.")
        #expect(problems.toShowInFinder == [Self.sections])
    }

    @Test func aChangeOverAFileThatCouldntBeReadIsRefusedAndSaid() {
        // Arrange
        let problems = LibraryProblems()
        let reads = Self.unreadSections(problems)

        // Act
        let allowed = reads.allowsChange(to: Self.sections, .isNotMade)

        // Assert
        #expect(!allowed)
        #expect(
            problems.message
                == "Your change to Song A's sections wasn't saved: what was saved before couldn't "
                + "be read, and saving would have erased it. Click Show in Finder and check that "
                + "you can open the file it selects. If your library is on an external drive, "
                + "check that the drive is connected. Then click Try Again, and make your change "
                + "again.")
        #expect(problems.toShowInFinder == [Self.sections])
    }

    @Test func aChangeToAnotherFileOfTheSongIsAllowed() {
        // Arrange
        let problems = LibraryProblems()
        let reads = Self.unreadSections(problems)

        // Act & Assert
        #expect(reads.allowsChange(to: Self.settings, .isNotMade))
    }

    @Test func tryAgainOnARefusedChangeReadsTheFileEvenAfterTheReadWasDismissed() {
        // Arrange: the read's failure dismissed, a change refused, and the
        // drive back
        let problems = LibraryProblems()
        let drive = Drive()
        let reads = Self.unreadSections(problems, drive: drive)
        reads.sayUnread()
        problems.dismiss()
        _ = reads.allowsChange(to: Self.sections, .isNotMade)
        drive.isAway = false

        // Act
        problems.tryAgain()

        // Assert: read, so a change may be made
        #expect(problems.message == nil)
        #expect(reads.allowsChange(to: Self.sections, .isNotMade))
    }

    @Test func anotherScreensReadDoesntVouchForAFileThisOneCouldntRead() {
        // Arrange: this screen couldn't read the sections; another could
        let problems = LibraryProblems()
        let reads = Self.unreadSections(problems)
        let other = SongFileReads(problems: problems)

        // Act
        other.read("Song A's sections", file: Self.sections) {}

        // Assert
        #expect(!reads.allowsChange(to: Self.sections, .isNotMade))
    }

    @Test func aRefusedChangeTriedAgainThatStillCantReadSaysTheRead() {
        // Arrange
        let problems = LibraryProblems()
        let reads = Self.unreadSections(problems)
        _ = reads.allowsChange(to: Self.sections, .isNotMade)

        // Act
        problems.tryAgain()

        // Assert
        #expect(
            problems.message?.hasPrefix(
                "Still couldn't read Song A's sections, so what was saved isn't shown") == true)
        #expect(!reads.allowsChange(to: Self.sections, .isNotMade))
    }

    @Test func aChangeThatLastsUntilLeftIsSaidAgainAfterTryAgainFails() {
        // Arrange: a fader moved, its refusal said, Try Again failed
        let problems = LibraryProblems()
        let reads = Self.unreadSections(problems)
        _ = reads.allowsChange(to: Self.sections, .lastsUntilLeft)
        problems.tryAgain()

        // Act: moved again
        _ = reads.allowsChange(to: Self.sections, .lastsUntilLeft)

        // Assert: it says again that the change won't be kept
        #expect(
            problems.message?.contains(
                "Your change to Song A's sections lasts only until you leave the song") == true)
    }

    @Test func aFileOneScreenReadIsNoLongerSaidUnread() {
        // Arrange: one screen couldn't read the sections, and said so
        let problems = LibraryProblems()
        let drive = Drive()
        Self.unreadSections(problems, drive: drive).sayUnread()
        drive.isAway = false

        // Act: the next screen reads them, and says what it read
        Self.unreadSections(problems, drive: drive).sayUnread()

        // Assert
        #expect(problems.message == nil)
    }

    @Test func aChangeThatCouldntReadItsFileWaitsForTryAgainThoughAnotherScreenReadsIt() {
        // Arrange: the heard key to keep, its file unread, so not saved
        let problems = LibraryProblems()
        let drive = Drive()
        let saved = Mutex(false)
        problems.readSongFile("Song A's key", file: Self.sections) {
            if drive.isAway { throw SongFile.Failure.unreadable }
            saved.withLock { $0 = true }
        }
        drive.isAway = false

        // Act: another screen reads the file, and says what it read
        Self.unreadSections(problems, drive: drive).sayUnread()

        // Assert: still said, and Try Again keeps the change
        #expect(problems.message?.contains("Song A's key") == true)
        problems.tryAgain()
        #expect(saved.withLock { $0 })
    }

    @Test func aReadChangesNothingShownUntilTheScreenSaysWhatItRead() {
        // Arrange: a file said unread, and a view showing the notice,
        // which would draw again; the next screen is made in a view's
        // initializer, which a change would run again, and again
        let problems = LibraryProblems()
        let drive = Drive()
        Self.unreadSections(problems, drive: drive).sayUnread()
        drive.isAway = false
        let changed = Mutex(false)
        withObservationTracking {
            _ = problems.message
        } onChange: {
            changed.withLock { $0 = true }
        }

        // Act
        _ = Self.unreadSections(problems, drive: drive)

        // Assert
        #expect(!changed.withLock { $0 })
    }

    @Test func aChangeRefusedOnOneScreenStaysSaidThoughAnotherReadsTheFile() {
        // Arrange: a fader moved over sections one screen couldn't read
        let problems = LibraryProblems()
        let drive = Drive()
        let reads = Self.unreadSections(problems, drive: drive)
        _ = reads.allowsChange(to: Self.sections, .lastsUntilLeft)
        drive.isAway = false

        // Act: another screen reads them
        _ = Self.unreadSections(problems, drive: drive)

        // Assert: the first screen's change still won't be kept, and says so
        #expect(problems.message?.contains("lasts only until you leave the song") == true)
    }

    @Test func aChangeThatLastsUntilTheSongIsLeftIsSaidOnce() {
        // Arrange: a fader moved, its refusal said and dismissed
        let problems = LibraryProblems()
        let reads = Self.unreadSections(problems)
        var saved = false
        reads.save("sections", ofSong: "Song A", file: Self.sections, ifUnread: .lastsUntilLeft) {
            saved = true
        }
        let said = problems.message
        problems.dismiss()

        // Act: moved again
        reads.save("sections", ofSong: "Song A", file: Self.sections, ifUnread: .lastsUntilLeft) {
            saved = true
        }

        // Assert
        #expect(!saved)
        #expect(
            said
                == "Your change to Song A's sections lasts only until you leave the song: what was "
                + "saved before couldn't be read, and saving would have erased it. Click Show in "
                + "Finder and check that you can open the file it selects. If your library is on "
                + "an external drive, check that the drive is connected. Then click Try Again to "
                + "put back what was saved.")
        #expect(problems.message == nil)
    }

    @Test func aFileReadSavesThroughTheNotice() {
        // Arrange
        let problems = LibraryProblems()
        let reads = SongFileReads(problems: problems)
        reads.read("Song A's sections", file: Self.sections) {}
        var saved = false

        // Act
        let worked = reads.save("sections", ofSong: "Song A", file: Self.sections) { saved = true }

        // Assert
        #expect(saved && worked)
    }

    @Test func aDamagedFileSetAsideIsSaidAndCanBeChanged() {
        // Arrange
        let problems = LibraryProblems()
        let reads = SongFileReads(problems: problems)
        reads.read("Song A's sections", file: Self.sections) {
            throw SongFile.Failure.damaged(setAside: "sections.damaged.json")
        }

        // Act
        reads.sayUnread()

        // Assert
        #expect(problems.help == "Song A's damaged file is kept as sections.damaged.json.")
        #expect(problems.toShowInFinder.map(\.lastPathComponent) == ["sections.damaged.json"])
        #expect(reads.allowsChange(to: Self.sections, .isNotMade))
    }

    @Test func aReadIsSaidOnlyOnce() {
        // Arrange: said, then dismissed
        let problems = LibraryProblems()
        let reads = Self.unreadSections(problems)
        reads.sayUnread()
        problems.dismiss()

        // Act: the screen says what it couldn't read again
        reads.sayUnread()

        // Assert
        #expect(problems.message == nil)
    }

    /// Song A's settings, whose save of 75% failed as it was open before,
    /// opened again: its settings file read with `read`.
    private static func openedAgain(
        _ problems: LibraryProblems, read: @escaping @MainActor () throws -> Void
    ) -> SongFileReads {
        problems.attempt(
            .notSaved("speed", ofSong: "Song A", subject: settings), keeping: "75%"
        ) { throw SongFile.Failure.unreadable }
        let reads = SongFileReads(problems: problems)
        reads.read("Song A's settings", file: settings, read)
        reads.sayUnread()
        return reads
    }

    @Test func aSongOpenedAgainPlaysItsChangeWaitingOverTheFileAndSavesIt() {
        // Arrange
        let problems = LibraryProblems()
        let reads = Self.openedAgain(problems) {}
        var shown: [String] = []
        var written: [String] = []

        // Act
        reads.playWaitingChange(to: Self.settings) { (waiting: String) in
            shown.append(waiting)
            return (waiting, { written.append(waiting) })
        }

        // Assert
        #expect(shown == ["75%"])
        #expect(written == ["75%"])
        #expect(!problems.wouldLoseSaves)
    }

    @Test func aSongOpenedAgainPlaysItsChangeWaitingOnceItsDamagedFileIsSetAside() {
        // Arrange
        let problems = LibraryProblems()
        let reads = Self.openedAgain(problems) {
            throw SongFile.Failure.damaged(setAside: "practice.damaged.json")
        }
        var shown: [String] = []
        var written: [String] = []

        // Act
        reads.playWaitingChange(to: Self.settings) { (waiting: String) in
            shown.append(waiting)
            return (waiting, { written.append(waiting) })
        }

        // Assert: what the screen shows is what the file now holds
        #expect(shown == ["75%"])
        #expect(written == ["75%"])
        #expect(!problems.wouldLoseSaves)
    }

    @Test func aSongOpenedAgainNeverWritesItsChangeWaitingOverAFileItCouldntRead() {
        // Arrange
        let problems = LibraryProblems()
        let reads = Self.openedAgain(problems) { throw SongFile.Failure.unreadable }
        var shown: [String] = []
        var written: [String] = []

        // Act
        reads.playWaitingChange(to: Self.settings) { (waiting: String) in
            shown.append(waiting)
            return (waiting, { written.append(waiting) })
        }

        // Assert: the read's failure and the change's both still said
        #expect(shown.isEmpty)
        #expect(written.isEmpty)
        #expect(problems.wouldLoseSaves)
        #expect(problems.message?.hasPrefix("Couldn't read Song A's settings") == true)
    }

    @Test func tryAgainSavesThroughTheScreenASongOpenedAgainIn() {
        // Arrange: the closed screen's save failed, then the open one's as
        // the song opened again
        let problems = LibraryProblems()
        let reads = Self.openedAgain(problems) {}
        var isFull = true
        var written: [String] = []
        let save: @MainActor () throws -> Void = {
            if isFull { throw SongFile.Failure.unreadable }
            written.append("open screen")
        }
        reads.playWaitingChange(to: Self.settings) { (waiting: String) in (waiting, save) }
        isFull = false

        // Act
        problems.tryAgain()

        // Assert: saved through the open screen
        #expect(written == ["open screen"])
    }
}
