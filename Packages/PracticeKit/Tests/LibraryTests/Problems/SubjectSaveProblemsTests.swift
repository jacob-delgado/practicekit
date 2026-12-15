import Foundation
import Library
import Testing

/// A save of a song's settings file writes all of it, naming only what
/// changed ("speed", then "mix and speed"): each save of it stands in for
/// the one before, whatever it names, so Try Again never writes an older
/// change over a newer one that saved. Saves of a journal record's
/// different values (how a session felt, how its song felt) each keep
/// their own failure, as only their own work redoes it.
@MainActor
struct SubjectSaveProblemsTests {
    private struct DiskFull: Error {}

    private static let settings = URL(filePath: "/Users/sam/Music/PracticeKit/Song A/practice.json")
    private static let speed = LibraryProblems.Problem.notSaved(
        "speed", ofSong: "Song A", subject: settings)

    @Test func aLaterSaveOfTheFileThatWorksEndsAnEarlierFailureNamedOtherwise() {
        // Arrange: Slower moved while the disk was full
        let problems = LibraryProblems()
        var written: [String] = []
        problems.attempt(.notSaved("speed", ofSong: "Song A", subject: Self.settings)) {
            throw DiskFull()
        }

        // Act: space freed, the fader moved, and that save works
        problems.attempt(.notSaved("mix and speed", ofSong: "Song A", subject: Self.settings)) {
            written.append("mix and speed")
        }

        // Assert: nothing older is left to write over it
        #expect(written == ["mix and speed"])
        #expect(problems.message == nil)
        #expect(!problems.canTryAgain)
        #expect(!problems.wouldLoseSaves)
    }

    @Test func twoFailedSavesOfTheFileLeaveTheLaterOneSaidAndTriedAgain() {
        // Arrange
        let problems = LibraryProblems()
        var tried: [String] = []
        var isFull = true
        problems.attempt(.notSaved("speed", ofSong: "Song A", subject: Self.settings)) {
            tried.append("speed")
            if isFull { throw DiskFull() }
        }

        // Act: a second change fails too, then space is freed
        problems.attempt(.notSaved("mix and speed", ofSong: "Song A", subject: Self.settings)) {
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

    @Test func aSongOpenedAgainSavesTheChangeWaitingThroughItsOwnScreen() {
        // Arrange: Slower moved while the disk was full, then space freed
        let problems = LibraryProblems()
        var written: [String] = []
        problems.attempt(Self.speed, keeping: "75%") { throw DiskFull() }

        // Act: the song opens again, playing the change
        problems.redoWaitingSave(of: Self.settings, keeping: "75%") { written.append("75%") }

        // Assert: saved, so the file read next holds it
        #expect(written == ["75%"])
        #expect(problems.message == nil)
        #expect(problems.unsaved(of: Self.settings) == nil)
    }

    @Test func aChangeWaitingThatStillCantBeSavedIsWhatTheSongOpensWith() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(
            .notSaved("speed", ofSong: "Song A", subject: Self.settings), keeping: "75%"
        ) { throw DiskFull() }

        // Act: the song opens again, the disk still full
        problems.redoWaitingSave(of: Self.settings, keeping: "75%") { throw DiskFull() }

        // Assert: what wasn't saved is kept, to play, and still said
        #expect(problems.unsaved(of: Self.settings) as? String == "75%")
        #expect(problems.message?.hasPrefix("Still couldn't save Song A's speed.") == true)
    }

    @Test func aChangeWaitingIsKeptThroughATryAgainThatFails() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(
            .notSaved("speed", ofSong: "Song A", subject: Self.settings), keeping: "75%"
        ) { throw DiskFull() }

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.unsaved(of: Self.settings) as? String == "75%")
    }

    @Test func aChangeWaitingIsKeptThroughATryAgainThatFailsBesideANewerFailure() {
        // Arrange: Slower moved while the disk was full, then the goal
        let problems = LibraryProblems()
        problems.attempt(Self.speed, keeping: "75%") { throw DiskFull() }
        problems.attempt(.notSaved("your goal")) { throw DiskFull() }

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.unsaved(of: Self.settings) as? String == "75%")
    }

    @Test func aChangeWaitingIsKeptThroughLeavingBesideANewerFailure() {
        // Arrange: Slower moved while the disk was full, then a read
        let problems = LibraryProblems()
        problems.attempt(Self.speed, keeping: "75%") { throw DiskFull() }
        problems.attempt(.notRead("this week")) { throw DiskFull() }

        // Act
        _ = problems.saveBeforeLeaving()

        // Assert
        #expect(problems.unsaved(of: Self.settings) as? String == "75%")
    }

    @Test func aChangePutAwayThatStillCantBeSavedAsItsSongOpensStaysPutAway() {
        // Arrange: Slower moved while the disk was full, put away; then
        // the goal
        let problems = LibraryProblems()
        problems.attempt(Self.speed, keeping: "75%") { throw DiskFull() }
        problems.dismiss()
        problems.attempt(.notSaved("your goal")) { throw DiskFull() }

        // Act: the song opens again, the disk still full
        problems.redoWaitingSave(of: Self.settings, keeping: "75%") { throw DiskFull() }

        // Assert: still kept, but not said again
        #expect(problems.unsaved(of: Self.settings) as? String == "75%")
        #expect(problems.message?.hasPrefix("Couldn't save your goal.") == true)
    }

    @Test func aChangeWaitingIsKeptThroughLeavingThatFailsToSaveIt() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(Self.speed, keeping: "75%") { throw DiskFull() }

        // Act: Quit saves before it asks, then the person cancels
        _ = problems.saveBeforeLeaving()

        // Assert: the song opened again still plays it
        #expect(problems.unsaved(of: Self.settings) as? String == "75%")
    }

    @Test func aFailedSaveOfTheFileWaitsUntilALaterOneWorks() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(Self.speed) { throw DiskFull() }
        let waited = problems.isSaveWaiting(of: Self.settings)

        // Act
        problems.attempt(.notSaved("mix", ofSong: "Song A", subject: Self.settings)) {}

        // Assert
        #expect(waited)
        #expect(!problems.isSaveWaiting(of: Self.settings))
    }
}
