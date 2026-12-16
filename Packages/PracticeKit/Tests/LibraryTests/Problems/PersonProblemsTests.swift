import Foundation
import Library
import Testing

/// What couldn't be done for one person stays theirs as someone else
/// practices: kept, said with their name, tried again for them.
@MainActor
struct PersonProblemsTests {
    private struct Failure: Error {}

    private let problems = LibraryProblems()
    private let alex = LibraryProblems.Owner(id: UUID(), name: "Alex")
    private let sam = LibraryProblems.Owner(id: UUID(), name: "Sam")
    private let day = Date(timeIntervalSince1970: 1_797_000_000)

    @Test func aSaveThatFailedForSomeoneStaysWhenTheNextPersonSavesTheSame() {
        // Arrange: Alex's goal for the day not saved, then Sam chosen
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal", of: day)) { throw Failure() }
        problems.personSwitched(to: sam)

        // Act: Sam's goal for the same day saved
        problems.owned(by: sam).attempt(.notSaved("your goal", of: day)) {}

        // Assert
        #expect(problems.canTryAgain)
    }

    @Test func theirOwnNextSaveOfTheSameReplacesIt() {
        // Arrange
        problems.personSwitched(to: alex)
        let theirs = problems.owned(by: alex)
        theirs.attempt(.notSaved("your goal", of: day)) { throw Failure() }

        // Act
        theirs.attempt(.notSaved("your goal", of: day)) {}

        // Assert
        #expect(!problems.canTryAgain)
    }

    @Test func whileTheyPracticeItIsSaidAsTheirs() {
        // Arrange
        problems.personSwitched(to: alex)

        // Act
        problems.owned(by: alex).attempt(.notSaved("your goal")) { throw Failure() }

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save your goal.") == true)
    }

    @Test func onceSomeoneElsePracticesItIsSaidWithTheirName() {
        // Arrange
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal")) { throw Failure() }

        // Act
        problems.personSwitched(to: sam)

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save Alex's goal.") == true)
    }

    @Test func workNamingNobodyIsSaidAsForThem() {
        // Arrange
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.couldNot("start today's quiz")) { throw Failure() }

        // Act
        problems.personSwitched(to: sam)

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't start today's quiz for Alex.") == true)
    }

    @Test func tryingAgainDoesItForThemAndSaysSoWithTheirName() {
        // Arrange: whether Alex finished the lesson not saved, Sam chosen
        problems.personSwitched(to: alex)
        var tries = 0
        problems.owned(by: alex).attempt(.notSaved("whether you finished the lesson")) {
            tries += 1
            throw Failure()
        }
        problems.personSwitched(to: sam)

        // Act
        problems.tryAgain()

        // Assert
        #expect(tries == 2)
        #expect(
            problems.message?.hasPrefix("Still couldn't save whether Alex finished the lesson.")
                == true)
    }

    @Test func aReadThatFailedForSomeoneGoesAsSomeoneElseIsChosen() {
        // Arrange
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notRead("your goals")) { throw Failure() }

        // Act
        problems.personSwitched(to: sam)

        // Assert
        #expect(problems.message == nil)
    }

    @Test func whatFailedForSomeoneRemovedGoesWithThem() {
        // Arrange
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal")) { throw Failure() }
        problems.personSwitched(to: sam)

        // Act
        problems.personRemoved(alex.id)

        // Assert
        #expect(!problems.canTryAgain)
    }

    /// A take not saved, said where its save failed rather than as it was
    /// attempted, is still its recorder's: said with their name once
    /// someone else practices, never as theirs.
    @Test func workSaidAsItFailedIsTheirsOnceSomeoneElsePractices() {
        // Arrange
        problems.personSwitched(to: alex)
        problems.owned(by: alex).say(
            .notSaved("your take recorded along with Harbor Road"), as: UUID(),
            failedWith: Failure()
        ) {}

        // Act
        problems.personSwitched(to: sam)

        // Assert
        #expect(
            problems.message?.hasPrefix(
                "Couldn't save Alex's take recorded along with Harbor Road.") == true)
    }

    /// A song's title is said as it is, never as anyone's, though it says
    /// "you" or is part of "your": one take of it not saved, or several.
    @Test(arguments: [1, 2], ["love you to", "you", "our", "o", "r"])
    func aSongsTitleIsNeverSaidAsSomeonesOwn(takes: Int, title: String) {
        // Arrange
        problems.personSwitched(to: alex)
        let take = LibraryProblems.Problem.notSaved(
            "your take recorded along with \(title)",
            several: "of your takes recorded along with \(title)", naming: title)
        for _ in 0..<takes {
            problems.owned(by: alex).say(take, as: UUID(), failedWith: Failure()) {}
        }

        // Act
        problems.personSwitched(to: sam)

        // Assert
        let whose = takes == 1 ? "Alex's take" : "2 of Alex's takes"
        #expect(
            problems.message?.hasPrefix("Couldn't save \(whose) recorded along with \(title).")
                == true)
    }

    /// Try Again never saves a take into the folder of someone removed.
    @Test func workSaidAsItFailedGoesWithThemWhenTheyAreRemoved() {
        // Arrange
        problems.personSwitched(to: alex)
        var saves = 0
        problems.owned(by: alex).say(
            .notSaved("your take recorded along with Harbor Road"), as: UUID(),
            failedWith: Failure()
        ) { saves += 1 }
        problems.personSwitched(to: sam)

        // Act
        problems.personRemoved(alex.id)
        problems.tryAgain()

        // Assert
        #expect(problems.message == nil)
        #expect(saves == 0)
    }

    /// A take ended by its recorder's removal fails to save only after
    /// they are removed: neither Try Again nor Quit ever saves it.
    @Test func workSaidAsItFailedAfterTheyAreRemovedIsNeverDone() {
        // Arrange
        problems.personSwitched(to: sam)
        problems.personRemoved(alex.id)
        var saves = 0

        // Act
        problems.owned(by: alex).say(
            .notSaved("your take recorded along with Harbor Road"), as: UUID(),
            failedWith: Failure()
        ) { saves += 1 }
        problems.tryAgain()
        let nothingLost = problems.saveBeforeLeaving()

        // Assert
        #expect(problems.message == nil)
        #expect(nothingLost)
        #expect(saves == 0)
    }

    @Test func workDoneForSomeoneRemovedIsNotSaidWhenItFails() {
        // Arrange
        problems.personSwitched(to: sam)
        problems.personRemoved(alex.id)

        // Act
        problems.owned(by: alex).attempt(.notSaved("your goal", of: day)) { throw Failure() }

        // Assert
        #expect(problems.message == nil)
    }

    /// Someone removed by mistake and restored from a backup at once, in
    /// the same session, is one of the people again: what fails for them
    /// is said and kept, never lost unsaid.
    @Test func workForSomeoneRemovedAndReadAgainIsSaidWhenItFails() {
        // Arrange
        problems.personSwitched(to: sam)
        problems.personRemoved(alex.id)
        problems.peopleRead([alex.id, sam.id])
        problems.personSwitched(to: alex)

        // Act
        problems.owned(by: alex).attempt(.notSaved("your goal", of: day)) { throw Failure() }

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save your goal") == true)
        #expect(problems.canTryAgain)
    }

    /// While nobody practices, as the people couldn't be read, saying so
    /// stays: its Try Again is the way to read them, and Record points
    /// at it.
    @Test func thePeopleNotReadStaySaidWhileNobodyPractices() {
        // Arrange
        problems.attempt(.peopleNotRead) { throw Failure() }

        // Act
        problems.dismiss()

        // Assert
        #expect(!problems.canDismiss)
        #expect(problems.message?.hasPrefix("Couldn't read the people who practice here") == true)
    }

    /// While nobody practices, the people not read are named over anything
    /// that fails later: Record points at them, and they say why the
    /// notice can't be put away.
    @Test func thePeopleNotReadAreNamedWhileNobodyPractices() {
        // Arrange
        problems.attempt(.peopleNotRead) { throw Failure() }

        // Act
        problems.attempt(.songsNotListed(by: "the window")) { throw Failure() }

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't read the people who practice here") == true)
    }

    /// Read again as someone practices, the people not read can be put
    /// away, as anything else can: recording and saving go on.
    @Test func thePeopleNotReadAsSomeonePracticesCanBePutAway() {
        // Arrange
        problems.personSwitched(to: alex)
        problems.attempt(.peopleNotRead) { throw Failure() }

        // Act
        problems.dismiss()

        // Assert
        #expect(problems.message == nil)
    }

    @Test func whatFailedForTheLibraryStaysWhoeverPractices() {
        // Arrange: a song's key, which is everyone's, not saved
        problems.personSwitched(to: alex)
        problems.attempt(.notSaved("the song's key", of: "Harbor Road")) { throw Failure() }

        // Act: Sam chosen
        problems.personSwitched(to: sam)

        // Assert: still said, as no one's
        #expect(problems.message?.hasPrefix("Couldn't save the song's key.") == true)

        // Act: Sam saves the key
        problems.attempt(.notSaved("the song's key", of: "Harbor Road")) {}

        // Assert: the newer save replaced it
        #expect(!problems.canTryAgain)
    }

    @Test func theirNextSaveOfTheSameReplacesItThoughTheyWereRenamed() {
        // Arrange: Alex's goal not saved, then Alex renamed Alexa
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal", of: day)) { throw Failure() }
        let alexa = LibraryProblems.Owner(id: alex.id, name: "Alexa")
        problems.personRenamed(alexa)

        // Act
        problems.owned(by: alexa).attempt(.notSaved("your goal", of: day)) {}

        // Assert
        #expect(!problems.canTryAgain)
    }

    @Test func itIsSaidWithTheNameTheyHaveNow() {
        // Arrange: Alex's goal not saved, Sam chosen
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal")) { throw Failure() }
        problems.personSwitched(to: sam)

        // Act
        problems.personRenamed(LibraryProblems.Owner(id: alex.id, name: "Alexa"))

        // Assert
        #expect(problems.message?.hasPrefix("Couldn't save Alexa's goal.") == true)
    }

    @Test func dismissingLeavesSomeoneElsesToWaitForThem() {
        // Arrange: Alex's lesson not saved; Sam chosen, Sam's answer not saved
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("whether you finished the lesson")) {
            throw Failure()
        }
        problems.personSwitched(to: sam)
        problems.owned(by: sam).attempt(.notSaved("your answer")) { throw Failure() }

        // Act
        problems.dismiss()

        // Assert: nothing said to Sam
        #expect(problems.message == nil)
        #expect(!problems.canTryAgain)
    }

    @Test func whatWaitsIsSaidWhenTheyAreChosen() {
        // Arrange: Alex's lesson not saved, Sam chosen and dismissed it
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("whether you finished the lesson")) {
            throw Failure()
        }
        problems.personSwitched(to: sam)
        problems.dismiss()

        // Act
        problems.personSwitched(to: alex)

        // Assert
        #expect(
            problems.message?.hasPrefix("Couldn't save whether you finished the lesson.") == true)
    }

    @Test func tryingAgainLeavesWhatWaitsForThem() {
        // Arrange: Alex's lesson waits; Sam's answer not saved
        problems.personSwitched(to: alex)
        var alexTries = 0
        problems.owned(by: alex).attempt(.notSaved("whether you finished the lesson")) {
            alexTries += 1
            throw Failure()
        }
        problems.personSwitched(to: sam)
        problems.dismiss()
        problems.owned(by: sam).attempt(.notSaved("your answer")) { throw Failure() }

        // Act
        problems.tryAgain()

        // Assert
        #expect(alexTries == 1)
    }

    @Test func aReadThatFailedForSomeoneNotPracticingIsNotSaid() {
        // Arrange
        problems.personSwitched(to: sam)

        // Act: a read for Alex, whose screens have gone
        problems.owned(by: alex).attempt(.notRead("your goals")) { throw Failure() }

        // Assert
        #expect(problems.message == nil)
    }

    @Test func workThatWorkedOnTryingAgainIsCounted() {
        // Arrange: Alex's goal not saved, then the disk freed
        problems.personSwitched(to: alex)
        var isFull = true
        problems.owned(by: alex).attempt(.notSaved("your goal")) {
            if isFull { throw Failure() }
        }
        isFull = false

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.retriesThatWorked == 1)
    }

    @Test func workThatFailsAgainIsNotCounted() {
        // Arrange
        problems.personSwitched(to: alex)
        problems.owned(by: alex).attempt(.notSaved("your goal")) { throw Failure() }

        // Act
        problems.tryAgain()

        // Assert
        #expect(problems.retriesThatWorked == 0)
    }
}

/// A person's own song files (their takes): a read that failed is theirs,
/// and a list set aside is said to them alone.
@MainActor
struct PersonSongFileProblemsTests {
    private let problems = LibraryProblems()
    private let alex = LibraryProblems.Owner(id: UUID(), name: "Alex")
    private let sam = LibraryProblems.Owner(id: UUID(), name: "Sam")
    private let samsTakes = URL(
        filePath: "/Library/Harbor Road/takes/Sam", directoryHint: .isDirectory)

    @Test func aReadOfTheirFileThatFailedGoesAsSomeoneElseIsChosen() {
        // Arrange
        problems.personSwitched(to: sam)
        problems.owned(by: sam).songFileFailed(
            "Harbor Road's takes", file: samsTakes.appending(path: "takes.json"),
            SongFile.Failure.unreadable
        ) {}

        // Act
        problems.personSwitched(to: alex)

        // Assert
        #expect(problems.message == nil)
        #expect(problems.toShowInFinder.isEmpty)
    }

    @Test func aReadOfTheirFileFailingAsSomeoneElsePracticesIsNotSaid() {
        // Arrange
        problems.personSwitched(to: alex)

        // Act: a read of Sam's takes, whose screen has gone
        problems.owned(by: sam).songFileFailed(
            "Harbor Road's takes", file: samsTakes.appending(path: "takes.json"),
            SongFile.Failure.unreadable
        ) {}

        // Assert
        #expect(problems.message == nil)
    }

    @Test func theirFileSetAsideWaitsUntilTheyPractice() {
        // Arrange: Sam's list set aside as a save of theirs ends, Alex practicing
        problems.personSwitched(to: alex)
        problems.owned(by: sam).noteDamaged(
            "Harbor Road's takes", keptAs: "takes.damaged.json", in: samsTakes)

        // Act & Assert: unsaid to Alex, and kept through Alex's dismissing
        #expect(problems.message == nil)
        #expect(problems.toShowInFinder.isEmpty)
        problems.dismiss()
        problems.personSwitched(to: sam)
        #expect(problems.message == "Couldn't read Harbor Road's takes, so they start empty.")
        #expect(problems.toShowInFinder == [samsTakes.appending(path: "takes.damaged.json")])
    }

    @Test func theirFileSetAsideGoesWithThemWhenTheyAreRemoved() {
        // Arrange
        problems.personSwitched(to: alex)
        problems.owned(by: sam).noteDamaged(
            "Harbor Road's takes", keptAs: "takes.damaged.json", in: samsTakes)

        // Act
        problems.personRemoved(sam.id)
        problems.owned(by: sam).noteDamaged(
            "Night Drive's takes", keptAs: "takes.damaged.json", in: samsTakes)
        problems.personSwitched(to: sam)

        // Assert: neither said, the folder of both gone with them
        #expect(problems.message == nil)
    }

    @Test func theirFileSetAsideOnceTheyAreReadAgainIsSaid() {
        // Arrange
        problems.personSwitched(to: alex)
        problems.owned(by: sam).noteDamaged(
            "Harbor Road's takes", keptAs: "takes.damaged.json", in: samsTakes)
        problems.personRemoved(sam.id)

        // Act: Sam back under the same ID, from a backup
        problems.peopleRead([alex.id, sam.id])
        problems.owned(by: sam).noteDamaged(
            "Night Drive's takes", keptAs: "takes.damaged.json", in: samsTakes)
        problems.personSwitched(to: sam)

        // Assert: only the list set aside since
        #expect(problems.message == "Couldn't read Night Drive's takes, so they start empty.")
    }
}
