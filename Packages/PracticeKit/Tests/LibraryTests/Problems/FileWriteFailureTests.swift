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
