import Library
import Testing

/// What Quit asks before it loses anything, and what it offers.
struct QuitQuestionTests {
    private let notSaved =
        "Couldn't save Song A's mix and speed. If you quit now, Song A opens next time as it "
        + "was before these changes. Check that your Mac has free space, then click Try Again."

    @Test func quittingThatLosesNothingAsksNothing() {
        // Arrange
        let question = QuitQuestion(everythingElseIsSaved: true)

        // Act & Assert
        #expect(question.isEmpty)
    }

    @Test func aSaveThatFailedIsAskedWithTryAgainFirst() {
        // Arrange
        let question = QuitQuestion(notSaved: notSaved, everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert: Return tries again; Escape cancels
        #expect(question.title == "Some changes couldn't be saved")
        #expect(question.text == notSaved + "\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Try Again", "Quit Anyway", "Cancel"])
        #expect(choices.map(\.answer) == [.tryAgain, .quitAnyway, .stay])
    }

    /// "Everything else is saved." only when Quit knows it is.
    @Test func everythingElseIsSaidSavedOnlyWhenItIs() {
        // Arrange
        let question = QuitQuestion(notSaved: notSaved, everythingElseIsSaved: false)

        // Act
        let text = question.text

        // Assert
        #expect(text == notSaved)
    }

    /// Once quitting has ended the take, the playing and the session,
    /// staying wouldn't put them back: Cancel isn't offered.
    @Test func aSaveThatFailedAsQuittingEndedThingsOffersNoCancel() {
        // Arrange
        let question = QuitQuestion(
            notSaved: notSaved, everythingElseIsSaved: true, hasEndedWhatQuittingEnds: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(choices.map(\.title) == ["Try Again", "Quit Anyway"])
    }

    /// A change kept only until its song is left can't be saved by
    /// trying again: Quit asks with Cancel first.
    @Test func aChangeKeptUntilLeftIsAskedWithoutTryAgain() {
        // Arrange
        let kept =
            "Your change to Song A's speed couldn't be saved, as what was saved before "
            + "couldn't be read. If you quit now, it's lost."
        let question = QuitQuestion(keptUntilLeft: kept, everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.title == "Some changes couldn't be saved")
        #expect(question.text == kept + "\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Cancel", "Quit Anyway"])
    }

    /// A take still being saved past Quit's wait is lost by quitting: Quit
    /// asks, waiting again by default.
    @Test func aTakeStillBeingSavedIsAskedWithWaitFirst() {
        // Arrange
        let question = QuitQuestion(isSavingATake: true, everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.title == "A take is still being saved")
        #expect(question.text == "If you quit now, it's lost.\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Wait", "Quit Anyway"])
        #expect(choices.map(\.answer) == [.tryAgain, .quitAnyway])
    }

    @Test func aReplyNotKeptIsAskedWithTryAgainFirst() {
        // Arrange
        let reply =
            "This Mac couldn't keep your reply to Sam's report as you wrote it. If you quit "
            + "now, what you wrote since it was last kept is lost."
        let question = QuitQuestion(replies: [reply], everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.title == "Your reply isn't kept on this Mac")
        #expect(question.text == reply + "\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Try Again", "Quit Anyway", "Cancel"])
        #expect(choices.map(\.answer) == [.tryAgain, .quitAnyway, .stay])
    }

    /// The title gives the fact with its count, and the text what follows,
    /// naming the songs: it doesn't say the title again.
    @Test func songsStillImportingAreNamedWithKeepImportingFirst() {
        // Arrange
        let question = QuitQuestion(
            songsImporting: ["Song One", "Song Two"], everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(!question.isEmpty)
        #expect(question.title == "2 songs are still importing")
        #expect(
            question.text
                == "If you quit now, Song One and Song Two stop, and you'll need to import them "
                + "again.\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Keep Importing", "Quit Anyway"])
        #expect(choices.map(\.answer) == [.stay, .quitAnyway])
    }

    @Test func oneSongStillImportingIsSaidAsOne() {
        // Arrange
        let question = QuitQuestion(songsImporting: ["Song One"], everythingElseIsSaved: true)

        // Act
        let said = (question.title, question.text)

        // Assert
        #expect(said.0 == "1 song is still importing")
        #expect(
            said.1.hasPrefix(
                "If you quit now, Song One stops, and you'll need to import it again."))
    }

    @Test func manySongsImportingAreNamedUpToThree() {
        // Arrange
        let question = QuitQuestion(
            songsImporting: ["A", "B", "C", "D", "E"], everythingElseIsSaved: true)

        // Act
        let text = question.text

        // Assert
        #expect(text.hasPrefix("If you quit now, A, B, C, and 2 more stop,"))
    }

    /// Songs waiting for the instrument separator, its download put off,
    /// aren't importing: they are said to wait, and nothing is kept going.
    @Test func songsWaitingForTheSeparatorAreSaidToWait() {
        // Arrange
        let question = QuitQuestion(songsWaiting: ["Song Three"], everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.title == "1 song is waiting to import")
        #expect(
            question.text
                == "Song Three is waiting for the instrument separator. If you quit now, you'll "
                + "need to import it again.\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Cancel", "Quit Anyway"])
    }

    @Test func anExportRunningIsAskedWithKeepExportingFirst() {
        // Arrange
        let question = QuitQuestion(isExporting: true, everythingElseIsSaved: true)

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
        let question = QuitQuestion(
            notSaved: notSaved, songsImporting: ["Song One"], isExporting: true,
            everythingElseIsSaved: true)

        // Act
        let text = question.text

        // Assert: each said with its fact, as the title says another;
        // Try Again first, as it can save some of it
        #expect(question.title == "Some changes couldn't be saved")
        #expect(text.hasPrefix(notSaved + "\n\nSong One is still importing. If you quit now,"))
        #expect(text.contains("\n\nPractice mixes are still being made. If you quit now,"))
        #expect(text.hasSuffix("\n\nEverything else is saved."))
        #expect(question.choices.first?.answer == .tryAgain)
    }

    @Test func onlyQuitAnywayIsDestructive() {
        // Arrange
        let question = QuitQuestion(notSaved: notSaved, everythingElseIsSaved: true)

        // Act
        let destructive = question.choices.filter(\.isDestructive)

        // Assert
        #expect(destructive.map(\.title) == ["Quit Anyway"])
    }

    /// Escape chooses what stays, whatever it is called.
    @Test(arguments: [
        QuitQuestion(songsImporting: ["Song One"], everythingElseIsSaved: true),
        QuitQuestion(isExporting: true, everythingElseIsSaved: true),
        QuitQuestion(replies: ["Your reply isn't kept."], everythingElseIsSaved: true),
    ])
    func escapeStays(question: QuitQuestion) {
        // Act
        let escape = question.escapeChoice

        // Assert
        #expect(escape?.answer == .stay)
    }
}
