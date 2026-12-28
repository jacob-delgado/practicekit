import Foundation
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

        // Assert: a drive named only as an if, as most libraries are on
        // the Mac itself, and what wasn't saved said to be kept while
        // PracticeKit is open, as a crash loses it
        #expect(!worked)
        #expect(
            problems.message
                == "Couldn't save your goal. Check that your Mac has free space. If your library "
                + "is on an external drive, check that the drive is connected. Then click Try "
                + "Again. Until then, PracticeKit keeps what wasn't saved while it's open.")
        #expect(problems.canTryAgain)
    }

    @Test func workSavedOnlyInPartSaysWhatWasSavedAndWhatWasnt() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.notSaved("Harbor Road's tempo", of: "Harbor Road")) {
            throw LibraryProblems.PartlySaved(
                saved: "Harbor Road's new tempo",
                notDone: "move the runs played at its old tempo to match")
        }

        // Assert
        #expect(
            problems.message?.hasPrefix(
                "Saved Harbor Road's new tempo, but couldn't move the runs played at its old "
                    + "tempo to match. ") == true)
        #expect(problems.canTryAgain)
    }

    /// The journal is on the Mac, never on the library's drive, so its
    /// read names no drive.
    @Test func aFailedReadSaysWhatCouldNotBeRead() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.notRead("today's goals")) { throw DiskFull() }

        // Assert
        #expect(
            problems.message
                == "Couldn't read today's goals from your practice history. Click Try Again. If "
                + "that doesn't work, quit PracticeKit and open it again.")
    }

    /// The songs are listed from the library's folder, which may be on a
    /// drive or on the Mac.
    @Test func songsNotListedSayToCheckTheLibraryFolder() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.songsNotListed(by: "a window")) { throw DiskFull() }

        // Assert
        #expect(
            problems.message
                == "Couldn't list your songs. Check that your library's folder opens in Finder "
                + "(Settings › Library › Show in Finder). If it's on an external drive, check "
                + "that the drive is connected. Then click Try Again.")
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

        // Assert: said as still failing, so the click is seen to have
        // tried
        #expect(problems.message?.hasPrefix("Still couldn't save your goal.") == true)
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
        #expect(
            problems.message?.hasPrefix("Couldn't read this week from your practice history.")
                == true)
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

    @Test func aFailedSaveCanBeDismissed() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(.notSaved("your goal")) { throw DiskFull() }
        let couldDismiss = problems.canDismiss

        // Act
        problems.dismiss()

        // Assert
        #expect(couldDismiss)
        #expect(problems.message == nil)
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
}

/// A read of the library that couldn't open some of its folders.
extension LibraryProblemsTests {
    private static let library = URL(filePath: "/Music/PracticeKit", directoryHint: .isDirectory)

    @Test func aFolderThatCouldNotBeOpenedIsNamedAndShown() throws {
        // Arrange
        let problems = LibraryProblems()

        // Act: the library read, but for one folder
        problems.attempt(.songsNotListed(by: "the window")) {
            throw LibraryProblems.FoldersNotOpened(["Old/Locked"], in: Self.library)
        }

        // Assert: said with where to look, to read again
        #expect(
            problems.message
                == "Couldn't open the folder “Old/Locked” in your library, so any songs in it "
                + "aren't listed. They haven't been deleted, and your practice with them is "
                + "kept. Check that you can open it in Finder. If Finder can't either, select "
                + "it, choose File › Get Info, click the lock and give yourself Read & Write, "
                + "then click Try Again.")
        #expect(problems.toShowInFinder == [Self.library.appending(path: "Old/Locked")])
        #expect(problems.canTryAgain)
    }

    @Test func foldersThatCouldNotBeOpenedAreNamedAndShownTogether() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.songsNotListed(by: "the window")) {
            throw LibraryProblems.FoldersNotOpened(["Old", "Shared"], in: Self.library)
        }

        // Assert
        #expect(
            problems.message?.hasPrefix(
                "Couldn't open 2 folders in your library, “Old” and “Shared”, so any songs in "
                    + "them aren't listed.") == true)
        #expect(
            problems.toShowInFinder == [
                Self.library.appending(path: "Old"), Self.library.appending(path: "Shared"),
            ])
    }

    /// A removed person's takes that couldn't be deleted are tried again
    /// as the library next opens, so the person is told so.
    @Test func aDeletionThatFailsSaysItIsTriedAgainAsTheLibraryOpens() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.notDeleted("Sam's recorded takes", of: UUID())) { throw DiskFull() }

        // Assert
        #expect(
            problems.message
                == "Couldn't delete Sam's recorded takes. Check that your library's folder opens "
                + "in Finder (Settings › Library › Show in Finder). If it's on an external drive, "
                + "check that the drive is connected. Then click Try Again. Otherwise, "
                + "PracticeKit tries again the next time it opens.")
        #expect(problems.canTryAgain)
    }

    /// What the journal deletes, on the Mac, names no drive.
    @Test func aDeletionInTheJournalSaysItIsTriedAgainAsTheJournalOpens() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.notDeleted(fromJournal: "the practice of people who were removed")) {
            throw DiskFull()
        }

        // Assert
        #expect(
            problems.message
                == "Couldn't delete the practice of people who were removed. Click Try Again. "
                + "Otherwise, PracticeKit tries again the next time it opens.")
    }

    /// Said beginning with the removal, which worked, so a deletion that
    /// failed doesn't read as the removal failing.
    @Test func aRemovedPersonsTakesNotReachedSayTheyAreRemoved() {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.notDeleted("Sam's recorded takes", of: UUID())) {
            throw LibraryProblems.TakesNotDeleted(of: "Sam", .libraryNotReached)
        }

        // Assert
        #expect(
            problems.message
                == "Sam is removed, but PracticeKit couldn't reach your library to delete "
                + "Sam's recorded takes. Check that your library's folder opens in Finder "
                + "(Settings › Library › Show in Finder). If it's on an external drive, check "
                + "that the drive is connected. Then click Try Again. Otherwise, PracticeKit "
                + "tries again the next time it opens.")
    }

    /// The folder of a removed person's takes of a song that couldn't be
    /// deleted is named by its song, and shown in Finder itself, not the
    /// song's, as what needs putting right is in it.
    @Test func aRemovedPersonsTakesLeftInASongNameItAndShowTheirFolder() {
        // Arrange
        let problems = LibraryProblems()
        let theirs = Self.library.appending(path: "Harbor Road/takes/Sam")

        // Act
        problems.attempt(.notDeleted("Sam's recorded takes", of: UUID())) {
            throw LibraryProblems.TakesNotDeleted(
                of: "Sam", .foldersLeft([.init(song: "Harbor Road", folder: theirs)]))
        }

        // Assert
        #expect(
            problems.message
                == "Sam is removed, but Sam's recorded takes of “Harbor Road” couldn't be "
                + "deleted. Those of every other song are deleted. Click Show in Finder, choose "
                + "File › Get Info and click the lock. Give yourself Read & Write under Sharing "
                + "& Permissions, then choose Apply to enclosed items from the menu at the "
                + "bottom. Then click Try Again. Otherwise, PracticeKit tries again the next "
                + "time it opens.")
        #expect(problems.toShowInFinder == [theirs])
    }

    @Test func aRemovedPersonsTakesLeftInSongsNameThemTogether() {
        // Arrange
        let problems = LibraryProblems()
        let left = ["Old/Night Drive", "Harbor Road"].map { song in
            LibraryProblems.TakesNotDeleted.Left(
                song: song, folder: Self.library.appending(path: "\(song)/takes/Sam"))
        }
        let problem = LibraryProblems.Problem.notDeleted("Sam's recorded takes", of: UUID())
        problems.attempt(problem) {
            throw LibraryProblems.TakesNotDeleted(of: "Sam", .foldersLeft(left))
        }

        // Act
        problems.tryAgain()

        // Assert
        #expect(
            problems.message?.hasPrefix(
                "Sam is removed, but Sam's recorded takes of 2 songs, “Old/Night Drive” and "
                    + "“Harbor Road”, still couldn't be deleted. Those of every other song are "
                    + "deleted. Click Show in Finder, choose File › Get Info and click the "
                    + "lock.") == true)
        #expect(problems.toShowInFinder == left.map(\.folder))
    }

    /// A folder of takes, named in the sentences below.
    nonisolated private static let takesFolder = URL(filePath: "/Music/PracticeKit/takes")

    /// Once every take of someone removed was deleted, the journal forgets
    /// their name: a take of theirs found later that can't be deleted is
    /// said as someone removed's.
    @Test(arguments: [
        (
            LibraryProblems.TakesNotDeleted.Cause.libraryNotReached,
            "PracticeKit couldn't reach your library to delete the recorded takes of someone "
                + "removed."
        ),
        (
            .foldersLeft([.init(song: "Harbor Road", folder: LibraryProblemsTests.takesFolder)]),
            "The recorded takes of someone removed couldn't be deleted from “Harbor Road”. "
                + "Those of every other song are deleted."
        ),
        (
            .foldersLeft([
                .init(song: "Harbor Road", folder: LibraryProblemsTests.takesFolder),
                .init(song: "Night Drive", folder: LibraryProblemsTests.takesFolder),
            ]),
            "The recorded takes of someone removed couldn't be deleted from 2 songs, “Harbor "
                + "Road” and “Night Drive”. Those of every other song are deleted."
        ),
    ])
    func takesOfSomeoneRemovedWhoseNameIsGoneSayNoName(
        cause: LibraryProblems.TakesNotDeleted.Cause, sentence: String
    ) {
        // Arrange
        let problems = LibraryProblems()

        // Act
        problems.attempt(.notDeleted("the recorded takes of someone removed", of: UUID())) {
            throw LibraryProblems.TakesNotDeleted(of: nil, cause)
        }

        // Assert
        #expect(problems.message?.hasPrefix(sentence + " ") == true, "\(problems.message ?? "")")
    }

    /// Two removed people of one name are two problems, said apart: Try
    /// Again begins each anew, and each failing again is still its own.
    @Test func twoRemovedOfOneNameAreSaidApart() async {
        // Arrange: two Sams' takes not deleted, each begun again
        let problems = LibraryProblems()
        let notReached = LibraryProblems.TakesNotDeleted(of: "Sam", .libraryNotReached)
        var begun: [UUID] = []
        for sam in [UUID(), UUID()] {
            let beginAgain: @MainActor () -> Void = { begun.append(sam) }
            await problems.attempt(
                .notDeleted("Sam's recorded takes", of: sam), beginAgain: beginAgain
            ) {
                throw notReached
            }
        }
        problems.tryAgain()

        // Act: each fails again
        let beginNoMore: @MainActor () -> Void = {}
        for sam in begun {
            await problems.attempt(
                .notDeleted("Sam's recorded takes", of: sam), beginAgain: beginNoMore
            ) {
                throw notReached
            }
        }

        // Assert
        #expect(begun.count == 2)
        #expect(
            problems.message?.hasPrefix(
                "Sam is removed, but PracticeKit still couldn't reach your library") == true)
    }

    @Test func theLibraryReadInFullClearsTheFoldersNotOpened() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(.songsNotListed(by: "the window")) {
            throw LibraryProblems.FoldersNotOpened(["Old"], in: Self.library)
        }

        // Act: read again, every folder opened
        problems.attempt(.songsNotListed(by: "the window")) {}

        // Assert
        #expect(problems.message == nil)
        #expect(problems.toShowInFinder.isEmpty)
    }

    @Test func tryingAgainReadsEveryWindowsSongsAgain() {
        // Arrange: two windows couldn't open a folder
        let problems = LibraryProblems()
        var read: [String] = []
        for window in ["first", "second"] {
            var isFirst = true
            problems.attempt(.songsNotListed(by: window)) {
                if isFirst {
                    isFirst = false
                    throw LibraryProblems.FoldersNotOpened(["Old"], in: Self.library)
                }
                read.append(window)
            }
        }

        // Act
        problems.tryAgain()

        // Assert
        #expect(read == ["first", "second"])
        #expect(problems.message == nil)
    }

    @Test func aFolderThatStillCantBeOpenedSaysSo() {
        // Arrange
        let problems = LibraryProblems()
        problems.attempt(.songsNotListed(by: "the window")) {
            throw LibraryProblems.FoldersNotOpened(["Old"], in: Self.library)
        }

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.message?.hasPrefix("Still couldn't open the folder “Old”") == true)
    }
}

/// Work done over again, as the person marks the same lesson day twice:
/// a save of one subject sets it anew, so only the latest counts.
@MainActor
struct LibraryProblemsRepeatedWorkTests {
    private static let day = "2026-12-16"

    @Test func workThatFailedTwiceIsSaidOnce() {
        // Arrange
        let problems = LibraryProblems()
        let problem = LibraryProblems.Problem.notSaved("the lesson day", of: Self.day)
        problems.attempt(problem) { throw CocoaError(.fileReadNoPermission) }

        // Act
        problems.attempt(problem) { throw CocoaError(.fileReadNoPermission) }

        // Assert
        #expect(problems.message?.components(separatedBy: "Couldn't save").count == 2)
    }

    @Test func workThatWorksLaterIsNoLongerSaid() {
        // Arrange
        let problems = LibraryProblems()
        let problem = LibraryProblems.Problem.notSaved("the lesson day", of: Self.day)
        problems.attempt(problem) { throw CocoaError(.fileReadNoPermission) }

        // Act
        problems.attempt(problem) {}

        // Assert
        #expect(problems.message == nil)
    }

    @Test func whatWasDoneIsSaidWithWhereItIsUntilDismissed() {
        // Arrange
        let problems = LibraryProblems()
        let trashed = URL(filePath: "/Users/someone/.Trash/Earlier tracks of Harbor Road")
        let sentence = "Tracks an interrupted import left are in the Trash."

        // Act: told
        problems.tell(sentence, showing: [trashed])

        // Assert: said, shown in Finder, with nothing to try again
        #expect(problems.message == sentence)
        #expect(problems.toShowInFinder == [trashed])
        #expect(!problems.canTryAgain)

        // Act: dismissed
        problems.dismiss()

        // Assert
        #expect(problems.message == nil)
        #expect(problems.toShowInFinder.isEmpty)
    }
}
