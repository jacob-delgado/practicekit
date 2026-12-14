import Library
import Testing

/// What Quit asks before it loses anything, and what it offers.
struct QuitQuestionTests {
    private let notSaved =
        "Couldn't save Song A's mix and speed. If you quit now, the change is lost. Check that "
        + "your Mac has free space, then click Try Again."

    @Test func quittingThatLosesNothingAsksNothing() {
        // Arrange
        let question = QuitQuestion()

        // Act & Assert
        #expect(question.isEmpty)
    }

    @Test func aSaveThatFailedIsAskedWithTryAgainFirst() {
        // Arrange
        let question = QuitQuestion(notSaved: notSaved)

        // Act
        let choices = question.choices

        // Assert: Return tries again; Escape cancels
        #expect(question.title == "Some changes couldn't be saved")
        #expect(question.text == notSaved + "\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Try Again", "Quit Anyway", "Cancel"])
        #expect(choices.map(\.answer) == [.tryAgain, .quitAnyway, .stay])
    }

    @Test func aReplyNotSentIsAskedWithCancelFirst() {
        // Arrange
        let reply =
            "Your reply to Sam's report isn't sent. If you quit now, what you wrote is lost."
        let question = QuitQuestion(replies: [reply])

        // Act
        let choices = question.choices

        // Assert
        #expect(question.title == "Your reply isn't sent")
        #expect(question.text == reply + "\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Cancel", "Quit Anyway"])
        #expect(choices.map(\.answer) == [.stay, .quitAnyway])
    }

    @Test func songsStillImportingAreAskedWithKeepImportingFirst() {
        // Arrange: one importing, one waiting
        let question = QuitQuestion(songsImporting: 2)

        // Act
        let choices = question.choices

        // Assert
        #expect(!question.isEmpty)
        #expect(question.title == "Songs are still importing")
        #expect(
            question.text
                == "2 songs are still importing. If you quit now, they stop, and you'll need to "
                + "import them again.\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Keep Importing", "Quit Anyway"])
        #expect(choices.map(\.answer) == [.stay, .quitAnyway])
    }

    @Test func oneSongStillImportingIsSaidAsOne() {
        // Arrange
        let question = QuitQuestion(songsImporting: 1)

        // Act
        let text = question.text

        // Assert
        #expect(
            text.hasPrefix(
                "1 song is still importing. If you quit now, it stops, and you'll need to import "
                    + "it again."))
    }

    @Test func anExportRunningIsAskedWithKeepExportingFirst() {
        // Arrange
        let question = QuitQuestion(isExporting: true)

        // Act
        let choices = question.choices

        // Assert: what it made stays, and exporting again goes on from it
        #expect(!question.isEmpty)
        #expect(question.title == "Practice mixes are still being made")
        #expect(
            question.text
                == "If you quit now, the export stops. The mixes made so far are kept, and "
                + "exporting again goes on from them.\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Keep Exporting", "Quit Anyway"])
    }

    @Test func everythingQuittingWouldLoseIsAskedAtOnce() {
        // Arrange
        let question = QuitQuestion(notSaved: notSaved, songsImporting: 1, isExporting: true)

        // Act
        let text = question.text

        // Assert: Try Again first, as it can save some of it
        #expect(question.title == "Some changes couldn't be saved")
        #expect(text.hasPrefix(notSaved + "\n\n1 song is still importing."))
        #expect(text.contains("\n\nIf you quit now, the export stops."))
        #expect(text.hasSuffix("\n\nEverything else is saved."))
        #expect(question.choices.first?.answer == .tryAgain)
    }

    @Test func onlyQuitAnywayIsDestructive() {
        // Arrange
        let question = QuitQuestion(notSaved: notSaved)

        // Act
        let destructive = question.choices.filter(\.isDestructive)

        // Assert
        #expect(destructive.map(\.title) == ["Quit Anyway"])
    }
}
