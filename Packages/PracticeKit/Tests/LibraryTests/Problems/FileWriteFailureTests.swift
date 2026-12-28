import Foundation
import Library
import Testing

/// Why writing a file failed, read from what the write threw, as the
/// person can put it right.
struct FileWriteFailureTests {
    @Test(arguments: [
        (CocoaError(.fileWriteOutOfSpace) as any Error, FileWriteFailure.diskFull),
        (POSIXError(.ENOSPC), .diskFull),
        (CocoaError(.fileWriteNoPermission), .notAllowed),
        (CocoaError(.fileWriteVolumeReadOnly), .notAllowed),
        (POSIXError(.EACCES), .notAllowed),
        (POSIXError(.EPERM), .notAllowed),
        (POSIXError(.EROFS), .notAllowed),
        (NSError(domain: "com.apple.coreaudio.avfaudio", code: -54), .notAllowed),
        (NSError(domain: NSOSStatusErrorDomain, code: -61), .notAllowed),
        (NSError(domain: NSOSStatusErrorDomain, code: -46), .notAllowed),
        (NSError(domain: NSOSStatusErrorDomain, code: -34), .diskFull),
        (CocoaError(.fileReadUnknown), .other),
    ])
    func aFailureIsNamedByWhatWasThrown(thrown: any Error, failure: FileWriteFailure) {
        // Act
        let named = FileWriteFailure(thrown)

        // Assert
        #expect(named == failure)
    }

    /// Core Audio and AVFoundation wrap the file system's error in their
    /// own: the cause underneath names it.
    @Test func aFullDiskUnderAnotherErrorIsStillAFullDisk() {
        // Arrange
        let wrapped = NSError(
            domain: "com.apple.coreaudio.avfaudio", code: 28,
            userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC) as NSError])

        // Act
        let named = FileWriteFailure(wrapped)

        // Assert
        #expect(named == .diskFull)
    }
}

/// What a failed save advises, by why it failed.
private enum Advice {
    static let keptMeanwhile =
        " Until then, PracticeKit keeps what wasn't saved while it's open."
    static let outOfSpace =
        "Your Mac is out of space. Free up some space, then click Try Again."
    static let notAllowed =
        "PracticeKit isn't allowed to change the folder it saves in: it's locked, you can't "
        + "write to it, or its drive is read-only. Check it with File › Get Info in Finder, "
        + "then click Try Again."
    static let everyCheck =
        "Check that your Mac has free space. If your library is on an external drive, check "
        + "that the drive is connected. Then click Try Again."
}

/// A save that failed says what to do for why it failed, in the banner
/// and as Quit asks: freeing space for a full disk, unlocking the folder
/// for one that can't be changed; else both checks, as before.
@MainActor
struct FailedSaveCauseTests {
    @Test(arguments: [
        (CocoaError(.fileWriteOutOfSpace) as any Error, Advice.outOfSpace),
        (POSIXError(.EROFS), Advice.notAllowed),
        (CocoaError(.fileReadUnknown), Advice.everyCheck),
    ])
    func aFailedSaveSaysWhatToDoForWhyItFailed(thrown: any Error, advice: String) {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.notSaved("your take recorded along with Harbor Road")) {
            throw thrown
        }

        // Assert
        #expect(
            problems.message
                == "Couldn't save your take recorded along with Harbor Road. " + advice
                + Advice.keptMeanwhile)
    }

    /// Work the library does again as it opens says why it failed too.
    @Test func aTidyThatFailedSaysWhatToDoForWhyItFailed() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.notTidied("the session left open when PracticeKit last quit")) {
            throw POSIXError(.EACCES)
        }

        // Assert
        #expect(
            problems.message
                == "Couldn't save the session left open when PracticeKit last quit. "
                + Advice.notAllowed + " Otherwise, PracticeKit tries again the next time it opens.")
    }

    /// Saves said together, which failed for different reasons, say
    /// every check; alike, the one their reason asks.
    @Test(arguments: [
        (CocoaError(.fileWriteOutOfSpace) as any Error, Advice.outOfSpace),
        (CocoaError(.fileReadUnknown), Advice.everyCheck),
    ])
    func savesSaidTogetherSayWhatToDoForThemAll(secondThrew: any Error, advice: String) {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(.notSaved("your goal")) { throw CocoaError(.fileWriteOutOfSpace) }

        // Act
        problems.attempt(.notSaved("the lesson day")) { throw secondThrew }

        // Assert
        #expect(
            problems.message
                == "Couldn't save your goal and the lesson day. " + advice + Advice.keptMeanwhile)
    }

    /// Quit names why the saves it would lose failed, when they failed
    /// alike, and every check when they didn't.
    @Test(arguments: [
        (CocoaError(.fileWriteOutOfSpace) as any Error, Advice.outOfSpace),
        (CocoaError(.fileReadUnknown), Advice.everyCheck),
    ])
    func quitSaysWhatToDoForTheSavesItWouldLose(secondThrew: any Error, advice: String) {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(.notSaved("your goal")) { throw CocoaError(.fileWriteOutOfSpace) }

        // Act
        problems.attempt(.notSaved("the lesson day")) { throw secondThrew }

        // Assert
        #expect(
            problems.lost(by: .quitting)?.said
                == "Couldn't save your goal and the lesson day. If you quit now, these changes "
                + "are lost. " + advice)
    }
}

/// A take's recording that couldn't be saved or moved, said with its
/// folder: what to do for why, Show in Finder selecting the folder, and
/// the drive to free space on.
@MainActor
struct TakeFolderFailureTests {
    nonisolated private static let song = URL(
        filePath: "/Music/PracticeKit/Songs/A", directoryHint: .isDirectory)
    nonisolated private static let takes = song.appending(
        path: "takes", directoryHint: .isDirectory)
    nonisolated private static let backup = LibraryLocation.Disk.other(
        named: "Backup", at: URL(filePath: "/Volumes/Backup", directoryHint: .isDirectory))

    /// Each cause, where it failed, and what to do.
    nonisolated private static let advice: [(LibraryProblems.TakeFolderFailure, String)] = [
        (
            .songFolderGone,
            "Harbor Road's folder isn't in your library any more: it was moved in Finder or to "
                + "the Trash. Put it back, then click Try Again."
        ),
        (
            .libraryGone,
            "Your library's folder can't be found: its drive is disconnected, or the folder was "
                + "moved. Connect the drive, or put the folder back, then click Try Again."
        ),
        (
            .diskFull(.startup),
            "Your Mac is out of space. Free up some space, then click Try Again."
        ),
        (
            .diskFull(backup),
            "“Backup”, the drive your library is on, is full. Free up some space on it, then "
                + "click Try Again."
        ),
        (
            .notAllowed(folder: takes),
            "PracticeKit isn't allowed to change Harbor Road's takes folder. Click Show in "
                + "Finder, choose File › Get Info and turn Locked off. Then click the lock, give "
                + "yourself Read & Write under Sharing & Permissions, and choose Apply to "
                + "enclosed items from the menu at the bottom. Then click Try Again."
        ),
        (
            .notAllowed(folder: song),
            "PracticeKit isn't allowed to change Harbor Road's folder. Click Show in Finder, "
                + "choose File › Get Info and turn Locked off. Then click the lock, give yourself "
                + "Read & Write under Sharing & Permissions, and choose Apply to enclosed items "
                + "from the menu at the bottom. Then click Try Again."
        ),
        (
            .other,
            "Check that your Mac has free space. If your library is on an external drive, check "
                + "that the drive is connected. Then click Try Again."
        ),
    ]

    @Test(arguments: advice)
    func aTakeThatFailedSaysWhatToDoForWhy(
        failure: LibraryProblems.TakeFolderFailure, said: String
    ) {
        // Act
        let advice = failure.whatToDo(song: "Harbor Road", then: "click Try Again")

        // Assert
        #expect(advice == said)
    }

    @Test func aTakeThatCouldntBeSavedNamesAndShowsItsFolder() {
        // Arrange
        let problems = LibraryProblems()
        let failure = LibraryProblems.TakeFolderFailure.notAllowed(folder: Self.takes)

        // Act
        problems.say(
            .notSaved(
                "your take recorded along with Harbor Road",
                several: "of your takes recorded along with Harbor Road", naming: "Harbor Road"),
            as: UUID(), failedWith: failure
        ) { throw failure }

        // Assert
        #expect(
            problems.message
                == "Couldn't save your take recorded along with Harbor Road. "
                + failure.whatToDo(song: "Harbor Road", then: "click Try Again")
                + Advice.keptMeanwhile)
        #expect(problems.toShowInFinder == [Self.takes])
        #expect(problems.spaceToFree == nil)
    }

    /// Takes that failed alike are said together, as other saves are.
    @Test func takesThatFailedAlikeAreSaidTogether() {
        // Arrange
        let problems = LibraryProblems()
        let failure = LibraryProblems.TakeFolderFailure.notAllowed(folder: Self.takes)
        let take = LibraryProblems.Problem.notSaved(
            "your take recorded along with Harbor Road",
            several: "of your takes recorded along with Harbor Road", naming: "Harbor Road")
        problems.say(take, as: UUID(), failedWith: failure) { throw failure }

        // Act
        problems.say(take, as: UUID(), failedWith: failure) { throw failure }

        // Assert
        #expect(
            problems.message
                == "Couldn't save 2 of your takes recorded along with Harbor Road. "
                + failure.whatToDo(song: "Harbor Road", then: "click Try Again")
                + Advice.keptMeanwhile)
    }

    /// A take and another save that failed for different reasons say
    /// every check.
    @Test func aTakeAndASaveThatFailedApartSayEveryCheck() {
        // Arrange
        let problems = LibraryProblems()
        let failure = LibraryProblems.TakeFolderFailure.notAllowed(folder: Self.takes)
        problems.attempt(.notSaved("your goal")) { throw CocoaError(.fileWriteOutOfSpace) }

        // Act
        problems.say(
            .notSaved(
                "your take recorded along with Harbor Road",
                several: "of your takes recorded along with Harbor Road", naming: "Harbor Road"),
            as: UUID(), failedWith: failure
        ) { throw failure }

        // Assert
        #expect(
            problems.message
                == "Couldn't save your goal and your take recorded along with Harbor Road. "
                + Advice.everyCheck + Advice.keptMeanwhile)
    }

    /// A full drive is offered to free: the one a take was saved on, or
    /// the Mac for a save kept there; none for any other failure.
    @Test(arguments: [
        (
            LibraryProblems.TakeFolderFailure.diskFull(backup) as any Error,
            LibraryLocation.Disk?.some(backup)
        ),
        (CocoaError(.fileWriteOutOfSpace), LibraryLocation.Disk?.some(.startup)),
        (CocoaError(.fileReadUnknown), nil),
    ])
    func aFullDriveIsOfferedToFree(thrown: any Error, disk: LibraryLocation.Disk?) {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.say(.notSaved("your take"), as: UUID(), failedWith: thrown) { throw thrown }

        // Assert
        #expect(problems.spaceToFree == disk)
    }

    /// Quit asks about a take it would lose with what its failure asks.
    @Test func quitSaysWhatToDoForATakeThatCouldntBeSaved() {
        // Arrange
        let problems = LibraryProblems()
        let failure = LibraryProblems.TakeFolderFailure.diskFull(Self.backup)

        // Act
        problems.say(
            .notSaved(
                "your take recorded along with Harbor Road",
                several: "of your takes recorded along with Harbor Road", naming: "Harbor Road"),
            as: UUID(), failedWith: failure
        ) { throw failure }

        // Assert
        #expect(
            problems.lost(by: .quitting)?.said
                == "Couldn't save your take recorded along with Harbor Road. If you quit now, "
                + "the change is lost. "
                + failure.whatToDo(song: "Harbor Road", then: "click Try Again"))
    }
}
