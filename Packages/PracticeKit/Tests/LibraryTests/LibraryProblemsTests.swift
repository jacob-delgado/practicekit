import Library
import Observation
import Synchronization
import Testing

@MainActor
struct LibraryProblemsTests {
    private struct DiskFull: Error {}

    @Test func workThatSucceedsSaysNothing() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        let worked = problems.attempt(.notSaved("your goal")) {}

        // Assert
        #expect(worked)
        #expect(problems.message == nil)
    }

    @Test func workThatFailsSaysWhatWasNotDoneAndWhatToDo() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        let worked = problems.attempt(.notSaved("your goal")) { throw DiskFull() }

        // Assert
        #expect(!worked)
        #expect(problems.message?.hasPrefix("Couldn't save your goal. ") == true)
        #expect(problems.message?.contains("try again") == true)
        #expect(problems.canTryAgain)
    }

    @Test func aFailedReadSaysWhatCouldNotBeRead() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.notRead("today's goals")) { throw DiskFull() }

        // Assert
        #expect(
            problems.message?.hasPrefix("Couldn't read today's goals from your journal.") == true)
    }

    @Test func otherWorkSaysWhatCouldNotBeDone() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.couldNot("remove your goal")) { throw DiskFull() }

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't remove your goal. ") == true)
    }

    @Test func tryingAgainRedoesTheWorkAndClearsTheProblemWhenItWorks() {
        // Arrange: a save that fails once, then works
        let problems = LibraryProblems()
        var failures = 1
        var saves = 0
        problems.attempt(.notSaved("your goal")) {
            if failures > 0 {
                failures -= 1
                throw DiskFull()
            }
            saves += 1
        }

        // Act
        problems.tryAgain()

        // Assert
        #expect(saves == 1)
        #expect(problems.message == nil)
    }

    @Test func tryingAgainKeepsSayingSoWhileTheWorkStillFails() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(.notSaved("your goal")) { throw DiskFull() }

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save your goal.") == true)
    }

    @Test func tryingAgainRedoesEveryFailedWork() {
        // Arrange: two different saves failed
        let problems = LibraryProblems()
        var isFull = true
        var saved: [String] = []
        problems.attempt(.notSaved("your goal")) {
            if isFull { throw DiskFull() }
            saved.append("goal")
        }
        problems.attempt(.notSaved("the card's review")) {
            if isFull { throw DiskFull() }
            saved.append("review")
        }
        isFull = false

        // Act
        problems.tryAgain()

        // Assert
        #expect(saved == ["goal", "review"])
        #expect(problems.message == nil)
    }

    @Test func theLatestFailureIsTheOneSaid() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(.notSaved("your goal")) { throw DiskFull() }

        // Act
        problems.attempt(.notRead("this week")) { throw DiskFull() }

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't read this week from your journal.") == true)
    }

    @Test func everyFailedSaveIsTriedAgainEvenOfTheSameKind() {
        // Arrange: two reps failed to save
        let problems = LibraryProblems()
        var isFull = true
        var saved: [Int] = []
        for rep in [1, 2] {
            problems.attempt(.notSaved("your rep")) {
                if isFull { throw DiskFull() }
                saved.append(rep)
            }
        }
        isFull = false

        // Act
        problems.tryAgain()

        // Assert
        #expect(saved == [1, 2])
    }

    @Test func aSaveThatWorksLeavesAnEarlierFailedSaveToTryAgain() {
        // Arrange: the first rep failed to save, the second saved
        let problems = LibraryProblems()
        var isFull = true
        var saved: [Int] = []
        problems.attempt(.notSaved("your rep")) {
            if isFull { throw DiskFull() }
            saved.append(1)
        }
        isFull = false
        problems.attempt(.notSaved("your rep")) { saved.append(2) }

        // Act
        problems.tryAgain()

        // Assert
        #expect(saved == [2, 1])
        #expect(problems.message == nil)
    }

    @Test func aLaterSaveOfTheSameThingReplacesAnEarlierFailedOne() {
        // Arrange: one order of a setlist failed to save, the next saved
        let problems = LibraryProblems()
        var isFull = true
        var order = ["B", "A"]
        problems.attempt(.notSaved("your setlist's songs", of: 1)) {
            if isFull { throw DiskFull() }
            order = ["A", "B"]
        }
        isFull = false
        problems.attempt(.notSaved("your setlist's songs", of: 1)) { order = ["C", "A"] }

        // Act
        problems.tryAgain()

        // Assert
        #expect(order == ["C", "A"])
        #expect(problems.message == nil)
    }

    @Test func failedSavesOfDifferentThingsAreEachTriedAgain() {
        // Arrange: two setlists' songs failed to save
        let problems = LibraryProblems()
        var isFull = true
        var saved: [Int] = []
        for setlist in [1, 2] {
            problems.attempt(.notSaved("your setlist's songs", of: setlist)) {
                if isFull { throw DiskFull() }
                saved.append(setlist)
            }
        }
        isFull = false

        // Act
        problems.tryAgain()

        // Assert
        #expect(saved == [1, 2])
    }

    @Test func aReadThatWorksLaterClearsItsProblem() {
        // Arrange: a read failed, as a screen refreshed
        let problems = LibraryProblems()
        problems.attempt(.notRead("today's goals")) { throw DiskFull() }

        // Act: the next refresh reads them
        problems.attempt(.notRead("today's goals")) {}

        // Assert
        #expect(problems.message == nil)
    }

    @Test func onlyTheLatestOfAReadIsTriedAgain() {
        // Arrange: one person's goals failed to read, then another's
        let problems = LibraryProblems()
        var isFull = true
        var read: [String] = []
        for person in ["Ana", "Ben"] {
            problems.attempt(.notRead("today's goals")) {
                if isFull { throw DiskFull() }
                read.append(person)
            }
        }
        isFull = false

        // Act
        problems.tryAgain()

        // Assert
        #expect(read == ["Ben"])
    }

    @Test func dismissingForgetsTheProblemAndItsWork() {
        // Arrange
        let problems = LibraryProblems()
        var tries = 0
        problems.attempt(.notSaved("your goal")) {
            tries += 1
            throw DiskFull()
        }

        // Act
        problems.dismiss()
        problems.tryAgain()

        // Assert
        #expect(problems.message == nil)
        #expect(tries == 1)
    }

    @Test func aJournalThatCouldNotOpenSaysNothingIsBeingSaved() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.noteNotOpened()

        // Assert: there is nothing to try again; another folder is the way
        #expect(problems.message?.contains("isn't being saved") == true)
        #expect(!problems.canTryAgain)
        #expect(problems.isNotOpened)
    }

    /// Each kind of work, as test arguments must be sendable.
    enum Work: CaseIterable, Sendable {
        case read, saveOfAThing, save

        var problem: LibraryProblems.Problem {
            switch self {
            case .read: .notRead("the people")
            case .saveOfAThing: .notSaved("the goal", of: "goal-id")
            case .save: .notSaved("the rep")
            }
        }
    }

    @Test(arguments: Work.allCases)
    func workThatWorksWithNothingToClearChangesNothingShown(work: Work) {
        // Arrange: a view showing the notice, which would draw again
        let problems = LibraryProblems()
        let changed = Mutex(false)
        withObservationTracking {
            _ = problems.message
        } onChange: {
            changed.withLock { $0 = true }
        }

        // Act
        problems.attempt(work.problem) {}

        // Assert
        #expect(!changed.withLock { $0 })
    }

    @Test func aSongFileThatCantBeReadIsSaidToTryAgain() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.readSongFile("the song's sections") { throw SongFile.Failure.unreadable }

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
        problems.readSongFile("the song's sections") {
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
        problems.readSongFile("the song's sections") {
            throw SongFile.Failure.damaged(setAside: "sections.damaged.json")
        }

        // Assert: nothing to try again; it is kept, not lost
        #expect(
            problems.message
                == "Couldn't read the song's sections: its file was damaged, so that part starts "
                + "empty. The damaged file is kept beside the song as sections.damaged.json.")
        #expect(!problems.canTryAgain)
    }

    @Test func aDamagedSongFileSaidIsDismissed() {
        // Arrange
        let problems = LibraryProblems()
        problems.readSongFile("the song's key") {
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
        problems.songFileFailed("the song's mix and speed", SongFile.Failure.unreadable) {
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
            "the song's mix and speed", SongFile.Failure.damaged(setAside: "practice.damaged.json")
        ) {}

        // Assert
        #expect(problems.message?.hasSuffix("as practice.damaged.json.") == true)
        #expect(!problems.canTryAgain)
    }
}
