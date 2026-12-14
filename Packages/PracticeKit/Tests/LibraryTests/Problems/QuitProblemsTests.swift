import Foundation
import Library
import Testing

/// What quitting would lose: the saves that failed and wait for Try
/// Again, anyone's, tried again before the app asks.
@MainActor
struct QuitProblemsTests {
    private struct Failure: Error {}

    private let problems = LibraryProblems()
    private let alex = LibraryProblems.Owner(id: UUID(), name: "Alex")
    private let sam = LibraryProblems.Owner(id: UUID(), name: "Sam")

    @Test func aSaveThatFailedIsLostAtQuit() {
        // Act
        problems.attempt(.notSaved("Harbor Road's mix and speed")) { throw Failure() }

        // Assert
        #expect(problems.wouldLoseSaves)
        #expect(
            problems.lost(by: .quitting)
                == "Couldn't save Harbor Road's mix and speed. If you quit now, the change is "
                + "lost. Check that your Mac has free space and, if your library is on an "
                + "external drive, that it's connected, then click Try Again.")
    }

    @Test func aSaveThatFailedIsLostByChoosingAnotherLibrary() {
        // Act
        problems.attempt(.notSaved("Harbor Road's mix and speed")) { throw Failure() }

        // Assert
        #expect(
            problems.lost(by: .choosingAnotherLibrary)
                == "Couldn't save Harbor Road's mix and speed. If you choose another library "
                + "now, the change is lost. Check that your Mac has free space and, if your "
                + "library is on an external drive, that it's connected, then click Try Again.")
    }

    @Test func eachSongIsNamedOnceWithWhatOfItWasntSaved() {
        // Arrange
        let folder = URL(filePath: "/Library/Song A")
        problems.attempt(
            .notSaved("key name", ofSong: "Song A", subject: folder.appending(path: "key.json"))
        ) {
            throw Failure()
        }

        // Act
        problems.attempt(
            .notSaved(
                "mix, speed and Key", ofSong: "Song A",
                subject: folder.appending(path: "practice.json"))
        ) { throw Failure() }

        // Assert: the notice names what Quit would lose, as Quit does
        #expect(
            problems.lost(by: .quitting)
                == "Couldn't save Song A's key name, mix, speed and Key. If you quit now, those "
                + "changes are lost. Check that your Mac has free space and, if your library is on an "
                + "external drive, that it's connected, then click Try Again.")
        #expect(
            problems.message?.hasPrefix(
                "Couldn't save Song A's key name, mix, speed and Key. Check") == true)
    }

    @Test func aSongsPartsWithoutAnAndAreListed() {
        // Arrange
        problems.attempt(.notSaved("chords", ofSong: "Song A", subject: "chords")) {
            throw Failure()
        }

        // Act
        problems.attempt(.notSaved("lyrics", ofSong: "Song A", subject: "lyrics")) {
            throw Failure()
        }
        problems.attempt(.notSaved("your goal")) { throw Failure() }

        // Assert
        #expect(
            problems.lost(by: .quitting)?.hasPrefix(
                "Couldn't save Song A's chords and lyrics and your goal. If you quit") == true)
    }

    @Test func whatASongWorksOutAsItOpensIsntLostAtQuit() {
        // Act: the key heard in it
        problems.attempt(
            .notTidied(
                "key name", ofSong: "Song A", file: URL(filePath: "/Library/Song A/key.json"))
        ) { throw Failure() }

        // Assert
        #expect(problems.lost(by: .quitting) == nil)
        #expect(
            problems.message
                == "Couldn't save Song A's key name. Check that your Mac has free space and, if your "
                + "library is on an external drive, that it's connected, then click Try Again. "
                + "Otherwise, PracticeKit tries again the next time you open the song.")
    }

    @Test func whatIsntASaveIsntLostAtQuit() {
        // Act: a read, and work begun again by Try Again
        problems.attempt(.notRead("today's goals")) { throw Failure() }
        problems.attempt(.couldNot("start today's quiz")) { throw Failure() }

        // Assert
        #expect(!problems.wouldLoseSaves)
        #expect(problems.lost(by: .quitting) == nil)
    }

    @Test func workTheNextOpeningRedoesIsntLostAtQuit() {
        // Act
        problems.attempt(.notTidied("the session left open when PracticeKit last quit")) {
            throw Failure()
        }

        // Assert
        #expect(!problems.wouldLoseSaves)
        #expect(
            problems.message
                == "Couldn't save the session left open when PracticeKit last quit. Check that "
                + "your Mac has free space and, if your library is on an external drive, that "
                + "it's connected, then click Try Again. Otherwise, PracticeKit tries again the "
                + "next time it opens.")
    }

    @Test func aSaveThatFailedAndWasDismissedIsStillLostAtQuit() {
        // Arrange
        problems.attempt(.notSaved("Harbor Road's mix and speed")) { throw Failure() }

        // Act
        problems.dismiss()

        // Assert: put away, but not forgotten
        #expect(problems.message == nil)
        #expect(problems.wouldLoseSaves)
        #expect(
            problems.lost(by: .quitting)?.hasPrefix("Couldn't save Harbor Road's mix and speed.")
                == true)
    }

    @Test func savingBeforeQuittingSavesWhatWasDismissed() {
        // Arrange
        var isDriveBack = false
        var saved = 0
        problems.attempt(.notSaved("Harbor Road's mix and speed")) {
            guard isDriveBack else { throw Failure() }
            saved += 1
        }
        problems.dismiss()
        isDriveBack = true

        // Act
        let isSaved = problems.saveBeforeLeaving()

        // Assert
        #expect(isSaved)
        #expect(saved == 1)
        #expect(!problems.wouldLoseSaves)
    }

    @Test func aDismissedSaveStaysUnsaidAsPeopleSwitch() {
        // Arrange: Alex's own goal not saved, put away by Alex
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal")) { throw Failure() }
        problems.dismiss()

        // Act: Sam practices, then Alex again
        problems.personSwitched(to: sam)
        problems.personSwitched(to: alex)

        // Assert
        #expect(problems.message == nil)
        #expect(problems.wouldLoseSaves)
    }

    @Test func aSaveThatFailedElsewhereIsLostAtQuitAndSavedBeforeIt() {
        // Arrange: a take that couldn't be saved off the main actor
        var isDriveBack = false
        var saved = 0
        problems.say(.notSaved("the take recorded along with Song A"), failedWith: Failure()) {
            guard isDriveBack else { throw Failure() }
            saved += 1
        }
        let lost = problems.lost(by: .quitting)
        isDriveBack = true

        // Act
        let isSaved = problems.saveBeforeLeaving()

        // Assert
        #expect(lost?.hasPrefix("Couldn't save the take recorded along with Song A.") == true)
        #expect(isSaved)
        #expect(saved == 1)
    }

    @Test func aSaveWaitingForSomeoneElseIsLostAtQuitToo() {
        // Arrange: Alex's goal not saved, put away while Sam practices
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal")) { throw Failure() }
        problems.personSwitched(to: sam)
        problems.dismiss()

        // Act
        let lost = problems.lost(by: .quitting)

        // Assert
        #expect(problems.wouldLoseSaves)
        #expect(lost?.hasPrefix("Couldn't save Alex's goal. If you quit now,") == true)
    }

    @Test func savingBeforeQuittingSavesWhatWaitsForSomeoneElse() {
        // Arrange: Alex's goal not saved, put away while Sam practices
        problems.personSwitched(to: alex)
        var isDriveBack = false
        var saved = 0
        problems.owned(by: alex).attempt(.notSaved("your goal")) {
            guard isDriveBack else { throw Failure() }
            saved += 1
        }
        problems.personSwitched(to: sam)
        problems.dismiss()
        isDriveBack = true

        // Act
        let isSaved = problems.saveBeforeLeaving()

        // Assert
        #expect(isSaved)
        #expect(saved == 1)
        #expect(!problems.wouldLoseSaves)
    }

    @Test func aSaveThatFailsAgainBeforeQuittingIsSaidAsStillLost() {
        // Arrange
        problems.attempt(.notSaved("Harbor Road's mix and speed")) { throw Failure() }
        problems.attempt(.notSaved("your goal")) { throw Failure() }

        // Act
        let isSaved = problems.saveBeforeLeaving()

        // Assert
        #expect(!isSaved)
        #expect(
            problems.lost(by: .quitting)?.hasPrefix(
                "Still couldn't save Harbor Road's mix and speed and your goal. If you quit "
                    + "now, those changes are lost.") == true)
        #expect(
            problems.message?.hasPrefix(
                "Still couldn't save Harbor Road's mix and speed and your goal. Check") == true)
    }

    @Test func aSaveWaitingForSomeoneElseThatFailsAgainWaitsOn() {
        // Arrange: Alex's goal not saved, put away while Sam practices
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal")) { throw Failure() }
        problems.personSwitched(to: sam)
        problems.dismiss()

        // Act
        _ = problems.saveBeforeLeaving()

        // Assert: still Alex's to see, not said to Sam
        #expect(problems.wouldLoseSaves)
        #expect(problems.message == nil)
    }
}
