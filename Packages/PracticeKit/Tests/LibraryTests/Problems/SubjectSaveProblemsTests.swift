import Foundation
import Library
import Synchronization
import Testing

/// A save of a person's setup of a song writes all of it, naming only
/// what changed ("speed", then "mix and speed"): each save of it stands in
/// for the one before, whatever it names, so Try Again never writes an
/// older change over a newer one that saved. Saves of a journal record's
/// different values (how a session felt, how its song felt) each keep
/// their own failure, as only their own work redoes it.
@MainActor
struct SubjectSaveProblemsTests {
    private struct DiskFull: Error {}

    private static let setup = "Sam's setup of Song A"
    private static let speed = LibraryProblems.Problem.notSaved(
        "speed", ofSong: "Song A", subject: setup)

    @Test func aLaterSaveOfTheSetupThatWorksEndsAnEarlierFailureNamedOtherwise() {
        // Arrange: Slower moved while the disk was full
        let problems = LibraryProblems()
        var written: [String] = []
        problems.attempt(.notSaved("speed", ofSong: "Song A", subject: Self.setup)) {
            throw DiskFull()
        }

        // Act: space freed, the fader moved, and that save works
        problems.attempt(.notSaved("mix and speed", ofSong: "Song A", subject: Self.setup)) {
            written.append("mix and speed")
        }

        // Assert: nothing older is left to write over it
        #expect(written == ["mix and speed"])
        #expect(problems.message == nil)
        #expect(!problems.canTryAgain)
        #expect(!problems.wouldLoseSaves)
    }

    @Test func twoFailedSavesOfTheSetupLeaveTheLaterOneSaidAndTriedAgain() {
        // Arrange
        let problems = LibraryProblems()
        var tried: [String] = []
        var isFull = true
        problems.attempt(.notSaved("speed", ofSong: "Song A", subject: Self.setup)) {
            tried.append("speed")
            if isFull { throw DiskFull() }
        }

        // Act: a second change fails too, then space is freed
        problems.attempt(.notSaved("mix and speed", ofSong: "Song A", subject: Self.setup)) {
            tried.append("mix and speed")
            if isFull { throw DiskFull() }
        }
        let said = problems.message
        isFull = false
        problems.tryAgain()

        // Assert: said once, in the later words; only the later work redone
        #expect(said?.hasPrefix("Couldn't save Song A's mix and speed. ") == true)
        #expect(tried == ["speed", "mix and speed", "mix and speed"])
        #expect(problems.message == nil)
    }

    /// A change made while the setup couldn't be read is said at once,
    /// kept for Try Again, which reads it again and saves the change, and
    /// asked about by Quit.
    @Test func aChangeMadeWhileTheSetupWasntReadIsSaidAndAskedAboutAtQuit() {
        // Arrange
        let problems = LibraryProblems()

        // Act: Slower moved, and what was saved before still can't be read
        problems.attempt(Self.speed) {
            throw LibraryProblems.NotReadToChange(changed: "Song A's speed", readError: DiskFull())
        }

        // Assert
        #expect(
            problems.message
                == "Couldn't save your change to Song A's speed: what was saved before couldn't "
                + "be read, and saving would have erased it. Click Try Again to read it again "
                + "and save your change. Until then, PracticeKit keeps what wasn't saved while "
                + "it's open.")
        #expect(problems.wouldLoseSaves)
        #expect(
            problems.lost(by: .quitting)?.said
                == "Couldn't save your change to Song A's speed: what was saved before couldn't "
                + "be read, and saving would have erased it. If you quit now, Song A opens next "
                + "time as it was before this change. Click Try Again to read it again and save "
                + "your change.")
    }

    /// Sam slows Song A while its setup can't be read, leaves it, opens it
    /// again once it can be, and moves a fader: the slower speed, held for
    /// Try Again, is saved before the setup is read, so the fader's save
    /// keeps it rather than standing in for it.
    @Test func aChangeHeldOverAnUnreadSetupIsSavedBeforeTheSetupIsReadAgain() {
        // Arrange: the speed's save, which reads first, fails to read
        let problems = LibraryProblems()
        let canRead = Mutex(false)
        var saved: [String] = []
        problems.attempt(Self.speed) {
            guard canRead.withLock({ $0 }) else {
                throw LibraryProblems.NotReadToChange(
                    changed: "Song A's speed", readError: DiskFull())
            }
            saved.append("speed")
        }

        // Act: the song opens again, the setup now reads, and the fader
        // moves
        canRead.withLock { $0 = true }
        let mix = LibraryProblems.Problem.notSaved("mix", ofSong: "Song A", subject: Self.setup)
        problems.saveHeld(before: mix)
        saved.append("read")
        problems.attempt(mix) { saved.append("mix") }

        // Assert: the speed saved, then read with the rest, then the mix
        #expect(saved == ["speed", "read", "mix"])
        #expect(problems.message == nil)
        #expect(!problems.wouldLoseSaves)
    }

    /// Another setup's held change, or another person's, isn't this
    /// read's to save.
    @Test func aChangeHeldForAnotherSubjectWaitsForTryAgain() {
        // Arrange
        let problems = LibraryProblems()
        var saved: [String] = []
        let isFull = Mutex(true)
        problems.attempt(.notSaved("speed", ofSong: "Song B", subject: "Sam's setup of Song B")) {
            if isFull.withLock({ $0 }) { throw DiskFull() }
            saved.append("Song B")
        }

        // Act
        isFull.withLock { $0 = false }
        problems.saveHeld(before: Self.speed)

        // Assert
        #expect(saved.isEmpty)
        #expect(problems.wouldLoseSaves)
    }

    /// The read failed as the journal closed: the change goes with what
    /// the journal's notice says it lost, as its work holds the journal
    /// that closed.
    @Test func aChangeNotSavedOverAReadOfAClosedJournalIsntKept() {
        // Arrange
        struct JournalClosed: Error {}
        let problems = LibraryProblems(journalFailure: { $0 is JournalClosed ? .other : nil })
        problems.journalClosed()

        // Act
        problems.attempt(Self.speed) {
            throw LibraryProblems.NotReadToChange(
                changed: "Song A's speed", readError: JournalClosed())
        }

        // Assert
        #expect(problems.message == nil)
        #expect(!problems.wouldLoseSaves)
    }

    private static let session = UUID()

    @Test func twoValuesOfOneRecordThatFailAreBothSaidAndEachRedone() {
        // Arrange: the disk full as the session's summary saves
        let problems = LibraryProblems()
        var tried: [String] = []
        var isFull = true

        // Act: how the session felt, then how its song felt, both fail
        problems.attempt(.notSaved("how the session felt", of: Self.session)) {
            tried.append("session")
            if isFull { throw DiskFull() }
        }
        problems.attempt(.notSaved("how the song felt", of: Self.session)) {
            tried.append("song")
            if isFull { throw DiskFull() }
        }
        let said = problems.message
        isFull = false
        problems.tryAgain()

        // Assert: both said, and Try Again redoes each
        let both = "Couldn't save how the session felt and how the song felt."
        #expect(said?.hasPrefix(both) == true)
        #expect(tried == ["session", "song", "session", "song"])
        #expect(problems.message == nil)
    }

    @Test func anotherValueOfTheRecordSavedLeavesTheFailedOneSaid() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(.notSaved("how the session felt", of: Self.session)) {
            throw DiskFull()
        }

        // Act
        problems.attempt(.notSaved("how the song felt", of: Self.session)) {}

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save how the session felt.") == true)
        #expect(problems.wouldLoseSaves)
    }
}
