import Foundation
import Library
import Synchronization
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
            problems.lost(by: .quitting)?.said
                == "Couldn't save Harbor Road's mix and speed. If you quit now, the change is "
                + "lost. Check that your Mac has free space. If your library is on an external "
                + "drive, check that the drive is connected. Then click Try Again.")
    }

    @Test func aSaveThatFailedIsLostByChoosingAnotherLibrary() {
        // Act
        problems.attempt(.notSaved("Harbor Road's mix and speed")) { throw Failure() }

        // Assert
        #expect(
            problems.lost(by: .choosingAnotherLibrary)?.said
                == "Couldn't save Harbor Road's mix and speed. If you choose another library "
                + "now, the change is lost. Check that your Mac has free space. If your library "
                + "is on an external drive, check that the drive is connected. Then click Try "
                + "Again.")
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
                "speed and key setting", ofSong: "Song A",
                subject: folder.appending(path: "practice.json"))
        ) { throw Failure() }

        // Assert: the notice names what Quit would lose, as Quit does, and
        // Quit says what quitting does to the song
        #expect(
            problems.lost(by: .quitting)?.said
                == "Couldn't save Song A's key name, speed and key setting. If you quit now, "
                + "Song A opens next time as it was before these changes. Check that your Mac "
                + "has free space. If your library is on an external drive, check that the "
                + "drive is connected. Then click Try Again.")
        #expect(
            problems.message?.hasPrefix(
                "Couldn't save Song A's key name, speed and key setting. Check") == true)
    }

    /// Each change is counted, though two songs' are of the same part.
    @Test func twoSongsSamePartsAreTwoChanges() {
        // Arrange
        problems.attempt(
            .notSaved("key name", ofSong: "Song A", subject: URL(filePath: "/Song A/key.json"))
        ) { throw Failure() }

        // Act
        problems.attempt(
            .notSaved("key name", ofSong: "Song B", subject: URL(filePath: "/Song B/key.json"))
        ) { throw Failure() }

        // Assert
        #expect(
            problems.lost(by: .quitting)?.said.hasPrefix(
                "Couldn't save Song A's key name and Song B's key name. If you quit now, Song A "
                    + "and Song B open next time as they were before these changes.") == true)
    }

    /// A save that saved part of its work is said as the notice says it.
    @Test func aSavePartlyMadeIsSaidAsTheNoticeSaysIt() {
        // Arrange
        let partly = LibraryProblems.PartlySaved(
            saved: "Harbor Road's new tempo", notDone: "move its runs to match")

        // Act
        problems.attempt(.notSaved("Harbor Road's tempo")) { throw partly }

        // Assert
        #expect(
            problems.lost(by: .quitting)?.said.hasPrefix(
                "Saved Harbor Road's new tempo, but couldn't move its runs to match. If you quit "
                    + "now, the change is lost.") == true)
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
            problems.lost(by: .quitting)?.said.hasPrefix(
                "Couldn't save Song A's chords and lyrics and your goal. If you quit") == true)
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
                + "your Mac has free space. If your library is on an external drive, check that "
                + "the drive is connected. Then click Try Again. Otherwise, PracticeKit tries "
                + "again the next time it opens.")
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
            problems.lost(by: .quitting)?.said.hasPrefix(
                "Couldn't save Harbor Road's mix and speed.")
                == true)
    }

    @Test func savingBeforeQuittingSavesWhatWasDismissed() {
        // Arrange
        let isDriveBack = Mutex(false)
        var saved = 0
        problems.attempt(.notSaved("Harbor Road's mix and speed")) {
            guard isDriveBack.withLock({ $0 }) else { throw Failure() }
            saved += 1
        }
        problems.dismiss()
        isDriveBack.withLock { $0 = true }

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
        let isDriveBack = Mutex(false)
        var saved = 0
        problems.say(.notSaved("your take recorded along with Song A"), failedWith: Failure()) {
            guard isDriveBack.withLock({ $0 }) else { throw Failure() }
            saved += 1
        }
        let lost = problems.lost(by: .quitting)?.said
        isDriveBack.withLock { $0 = true }

        // Act
        let isSaved = problems.saveBeforeLeaving()

        // Assert
        #expect(lost?.hasPrefix("Couldn't save your take recorded along with Song A.") == true)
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
        let lost = problems.lost(by: .quitting)?.said

        // Assert
        #expect(problems.wouldLoseSaves)
        #expect(lost?.hasPrefix("Couldn't save Alex's goal. If you quit now,") == true)
    }

    @Test func savingBeforeQuittingSavesWhatWaitsForSomeoneElse() {
        // Arrange: Alex's goal not saved, put away while Sam practices
        problems.personSwitched(to: alex)
        let isDriveBack = Mutex(false)
        var saved = 0
        problems.owned(by: alex).attempt(.notSaved("your goal")) {
            guard isDriveBack.withLock({ $0 }) else { throw Failure() }
            saved += 1
        }
        problems.personSwitched(to: sam)
        problems.dismiss()
        isDriveBack.withLock { $0 = true }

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
            problems.lost(by: .quitting)?.said.hasPrefix(
                "Still couldn't save Harbor Road's mix and speed and your goal. If you quit "
                    + "now, these changes are lost.") == true)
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

    @Test func aSaveWaitingForSomeoneElseThatFailsAgainLeavesTheNoticeAsItWas() {
        // Arrange: Alex's goal not saved, put away while Sam practices;
        // then Sam's setlists couldn't be read
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal")) { throw Failure() }
        problems.personSwitched(to: sam)
        problems.dismiss()
        problems.owned(by: sam).attempt(.notRead("your setlists")) { throw Failure() }

        // Act
        _ = problems.saveBeforeLeaving()

        // Assert: Sam's read still said, Alex's goal still Alex's to see
        #expect(problems.message?.hasPrefix("Couldn't read your setlists") == true)
    }

    /// Each save lost is known apart from the sentence that says it, so a
    /// question asked again knows it, said "Still" once tried again.
    @Test func eachSaveLostIsKnownWhateverItsSentenceSays() {
        // Arrange
        let file = URL(filePath: "/Library/Song A/practice.json")
        problems.attempt(.notSaved("speed", ofSong: "Song A", subject: file)) { throw Failure() }
        problems.attempt(.notSaved("your goal")) { throw Failure() }
        let before = problems.lost(by: .quitting)

        // Act
        _ = problems.saveBeforeLeaving()
        let after = problems.lost(by: .quitting)

        // Assert
        #expect(before?.ids.count == 2)
        #expect(after?.said.hasPrefix("Still couldn't save") == true)
        #expect(after?.ids == before?.ids)
    }
}

/// Saves begun again through their caller, as the marking of a loop's
/// runs as a section's is, its spans a write each: leaving begins them
/// as Try Again does, and names one lost only once it fails again, or
/// when it never began, its caller gone.
extension QuitProblemsTests {
    /// A save begun again through its caller: it fails while `fails`
    /// says so, and begins nothing again once `isGone`.
    @MainActor
    private final class Marking {
        let problems: LibraryProblems
        var fails = true
        var isGone = false
        private(set) var tries = 0
        private var latest: Task<Bool, Never>?

        init(problems: LibraryProblems) {
            self.problems = problems
        }

        func mark() {
            latest = Task {
                await problems.attempt(.notSaved("your runs as Chorus's"), beginAgain: markAgain) {
                    await Task.yield()
                    tries += 1
                    if fails { throw Failure() }
                }
            }
        }

        private func markAgain() {
            guard !isGone else { return }
            mark()
        }

        func finished() async {
            _ = await latest?.value
        }
    }

    @Test func leavingBeginsASaveBegunAgainAndLosesNothingOnceItWorks() async {
        // Arrange: a marking that failed, its drive back
        let marking = Marking(problems: problems)
        marking.mark()
        await marking.finished()
        marking.fails = false

        // Act
        _ = problems.saveBeforeLeaving()
        await marking.finished()

        // Assert
        #expect(marking.tries == 2)
        #expect(problems.lost(by: .quitting) == nil)
        #expect(!problems.wouldLoseSaves)
    }

    @Test func aSaveBegunAgainAsLeavingThatFailsAgainIsLostAsStill() async {
        // Arrange
        let marking = Marking(problems: problems)
        marking.mark()
        await marking.finished()

        // Act
        _ = problems.saveBeforeLeaving()
        await marking.finished()

        // Assert
        #expect(marking.tries == 2)
        #expect(
            problems.lost(by: .quitting)?.said.hasPrefix(
                "Still couldn't save your runs as Chorus's. If you quit now") == true)
    }

    /// Try Again whose caller is gone begins nothing: the save isn't
    /// made, so leaving still names it, never letting it go unsaid.
    @Test func aSaveTriedAgainWhoseCallerIsGoneIsStillLostAtQuit() async {
        // Arrange
        let marking = Marking(problems: problems)
        marking.mark()
        await marking.finished()
        marking.isGone = true

        // Act
        problems.tryAgain()
        _ = problems.saveBeforeLeaving()

        // Assert
        #expect(marking.tries == 1)
        #expect(problems.wouldLoseSaves)
        #expect(problems.lost(by: .quitting)?.said.hasPrefix("Couldn't save your runs") == true)
    }
}
