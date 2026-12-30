import Foundation
import Library
import Testing

/// What Quit asks before it loses anything, and what it offers
/// (``LeavingQuestion``, quitting).
struct QuitQuestionTests {
    private let notSaved = LeavingQuestion.Lost(
        "Couldn't save Song A's mix and speed. If you quit now, Song A opens next time as it "
            + "was before these changes. Check that your Mac has free space, then click Try "
            + "Again.",
        ids: [UUID()])

    @Test func quittingThatLosesNothingAsksNothing() {
        // Arrange
        let question = LeavingQuestion(
            .quitting, goingOn: ["your practice session"], everythingElseIsSaved: true)

        // Act & Assert: what quitting ends, it ends unasked
        #expect(!question.needsAsking)
    }

    @Test func aSaveThatFailedIsAskedWithTryAgainFirst() {
        // Arrange
        let question = LeavingQuestion(.quitting, notSaved: notSaved, everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert: Return tries again; Escape cancels
        #expect(question.title == "Some changes couldn't be saved")
        #expect(question.text == notSaved.said + "\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Try Again", "Quit Anyway", "Cancel"])
        #expect(choices.map(\.answer) == [.tryAgain, .leave, .stay])
    }

    /// "Everything else is saved." only when Quit knows it is.
    @Test func everythingElseIsSaidSavedOnlyWhenItIs() {
        // Arrange
        let question = LeavingQuestion(.quitting, notSaved: notSaved, everythingElseIsSaved: false)

        // Act
        let text = question.text

        // Assert
        #expect(text == notSaved.said)
    }

    /// Once quitting has ended the take, the playing and the session,
    /// staying wouldn't put them back: Cancel isn't offered.
    @Test func aSaveThatFailedAsQuittingEndedThingsOffersNoCancel() {
        // Arrange
        let question = LeavingQuestion(
            .quitting, notSaved: notSaved, everythingElseIsSaved: true,
            phase: .afterEnding(accepted: LeavingQuestion(.quitting, everythingElseIsSaved: true)))

        // Act
        let choices = question.choices

        // Assert
        #expect(choices.map(\.title) == ["Try Again", "Quit Anyway"])
    }

    /// A take still being saved past Quit's wait is lost by quitting: Quit
    /// asks, waiting again by default, and Cancel goes back to the app,
    /// the take still saving, as the HIG's Cancel does.
    @Test func aTakeStillBeingSavedIsAskedWithWaitFirst() {
        // Arrange
        let question = LeavingQuestion(
            .quitting, takesSaving: [UUID()], everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.title == "A take is still being saved")
        #expect(question.text == "If you quit now, it's lost.\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Wait", "Quit Anyway", "Cancel"])
        #expect(choices.map(\.answer) == [.tryAgain, .leave, .stay])
    }

    /// Takes waiting, by their songs, with the question's title and
    /// text.
    struct TakesWaiting: Sendable {
        let songs: [String]
        let title: String
        let said: String
    }

    private static let takesWaitingSaid = [
        TakesWaiting(
            songs: ["Harbor Road"], title: "A take isn't in your practice history yet",
            said: "If you quit now, the take recorded along with Harbor Road leaves PracticeKit "
                + "for good: its recording stays in the song's folder, but can't be listed "
                + "again. Click Try Again to open your practice history and list it."),
        TakesWaiting(
            songs: ["Harbor Road", "Night Drive"],
            title: "Two takes aren't in your practice history yet",
            said: "If you quit now, the takes recorded along with Harbor Road and Night Drive "
                + "leave PracticeKit for good: their recordings stay in their songs' folders, "
                + "but can't be listed again. Click Try Again to open your practice history and "
                + "list them."),
    ]

    /// A take recorded as the journal closed waits outside it for its row
    /// until the journal opens again: quitting loses the row for good,
    /// its recording kept unlisted, so Quit asks, naming the song, with
    /// Try Again first, which opens the practice history and lists it.
    @Test(arguments: takesWaitingSaid)
    func takesWaitingForThePracticeHistoryAreAskedWithTryAgainFirst(waiting: TakesWaiting) {
        // Arrange
        let question = LeavingQuestion(
            .quitting,
            takesWaiting: Dictionary(uniqueKeysWithValues: waiting.songs.map { (UUID(), $0) }),
            everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.needsAsking)
        #expect(question.title == waiting.title)
        #expect(question.text == waiting.said + "\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Try Again", "Quit Anyway", "Cancel"])
        #expect(choices.map(\.answer) == [.tryAgain, .leave, .stay])
    }

    /// Two takes of one song name it once.
    @Test func takesWaitingOfOneSongNameItOnce() {
        // Arrange
        let question = LeavingQuestion(
            .quitting, takesWaiting: [UUID(): "Harbor Road", UUID(): "Harbor Road"],
            everythingElseIsSaved: true)

        // Act
        let text = question.text

        // Assert
        #expect(text.hasPrefix("If you quit now, the takes recorded along with Harbor Road leave"))
    }

    /// A take that came to wait as quitting ended the take being recorded
    /// is asked about, as more is lost than was accepted.
    @Test func aTakeThatCameToWaitAsQuittingEndedThingsIsAsked() {
        // Arrange
        let waiting = UUID()
        let accepted = LeavingQuestion(
            .quitting, takesWaiting: [waiting: "Harbor Road"], everythingElseIsSaved: true)

        // Act
        let after = LeavingQuestion(
            .quitting, takesWaiting: [waiting: "Harbor Road", UUID(): "Night Drive"],
            everythingElseIsSaved: true, phase: .afterEnding(accepted: accepted))

        // Assert: staying isn't offered, nor said
        #expect(after.needsAsking)
        #expect(after.choices.map(\.title) == ["Try Again", "Quit Anyway"])
        #expect(!after.text.contains("Cancel"))
    }

    @Test func aReplyNotKeptIsAskedWithTryAgainFirst() {
        // Arrange
        let reply = LeavingQuestion.Lost(
            "This Mac couldn't keep your reply to Sam's report as you wrote it. If you quit "
                + "now, what you wrote since it was last kept is lost.",
            ids: [UUID()])
        let question = LeavingQuestion(.quitting, replies: [reply], everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.title == "Your reply isn't kept on this Mac")
        #expect(question.text == reply.said + "\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Try Again", "Quit Anyway", "Cancel"])
        #expect(choices.map(\.answer) == [.tryAgain, .leave, .stay])
    }

    /// The title gives the fact with its count, and the text what follows,
    /// naming the songs: it doesn't say the title again.
    @Test func songsStillImportingAreNamedWithKeepImportingFirst() {
        // Arrange
        let question = LeavingQuestion(
            .quitting, songsImporting: ["Song One", "Song Two"], everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.needsAsking)
        #expect(question.title == "2 songs are still importing")
        #expect(
            question.text
                == "If you quit now, Song One and Song Two stop, and you'll need to import them "
                + "again.\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Keep Importing", "Quit Anyway"])
        #expect(choices.map(\.answer) == [.stay, .leave])
    }

    @Test func oneSongStillImportingIsSaidAsOne() {
        // Arrange
        let question = LeavingQuestion(
            .quitting, songsImporting: ["Song One"], everythingElseIsSaved: true)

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
        let question = LeavingQuestion(
            .quitting, songsImporting: ["A", "B", "C", "D", "E"], everythingElseIsSaved: true)

        // Act
        let text = question.text

        // Assert
        #expect(text.hasPrefix("If you quit now, A, B, C, and 2 more stop,"))
    }

    /// Songs waiting for the instrument separator, its download put off,
    /// aren't importing: they are said to wait, and nothing is kept going.
    @Test func songsWaitingForTheSeparatorAreSaidToWait() {
        // Arrange
        let question = LeavingQuestion(
            .quitting, songsWaiting: ["Song Three"], everythingElseIsSaved: true)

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

    /// An export runs only under its sheet, which refuses Quit while it
    /// works, so Quit never meets one, and never asks about one, as
    /// choosing another library does.
    @Test func quittingNeverAsksAboutAnExport() {
        // Arrange
        let question = LeavingQuestion(.quitting, export: .running, everythingElseIsSaved: true)

        // Act
        let needsAsking = question.needsAsking

        // Assert
        #expect(!needsAsking)
        #expect(question.title.isEmpty)
    }

    @Test func everythingQuittingWouldLoseIsAskedAtOnce() {
        // Arrange
        let question = LeavingQuestion(
            .quitting, notSaved: notSaved, songsImporting: ["Song One"],
            songsWaiting: ["Song Three"], everythingElseIsSaved: true)

        // Act
        let text = question.text

        // Assert: each said with its fact, as the title says another;
        // Try Again first, as it can save some of it
        #expect(question.title == "Some changes couldn't be saved")
        #expect(text.hasPrefix(notSaved.said + "\n\nSong One is still importing. If you quit now,"))
        #expect(text.contains("\n\nSong Three is waiting for the instrument separator. If you"))
        #expect(text.hasSuffix("\n\nEverything else is saved."))
        #expect(question.choices.first?.answer == .tryAgain)
    }

    @Test func onlyQuitAnywayIsDestructive() {
        // Arrange
        let question = LeavingQuestion(.quitting, notSaved: notSaved, everythingElseIsSaved: true)

        // Act
        let destructive = question.choices.filter(\.isDestructive)

        // Assert
        #expect(destructive.map(\.title) == ["Quit Anyway"])
    }

    /// Escape chooses what stays, whatever it is called.
    @Test(arguments: [
        LeavingQuestion(.quitting, songsImporting: ["Song One"], everythingElseIsSaved: true),
        LeavingQuestion(.quitting, takesSaving: [UUID()], everythingElseIsSaved: true),
        LeavingQuestion(
            .quitting, replies: [LeavingQuestion.Lost("Your reply isn't kept.", ids: [UUID()])],
            everythingElseIsSaved: true),
    ])
    func escapeStays(question: LeavingQuestion) {
        // Act
        let escape = question.escapeChoice

        // Assert
        #expect(escape?.answer == .stay)
    }

    /// Once quitting has ended what it ends, what the person accepted
    /// losing before is not asked about again.
    @Test func whatWasAcceptedBeforeQuittingEndedThingsIsntAskedAgain() {
        // Arrange
        let accepted = LeavingQuestion(
            .quitting, notSaved: notSaved, songsImporting: ["Song One"],
            everythingElseIsSaved: true)

        // Act
        let again = LeavingQuestion(
            .quitting, notSaved: notSaved, songsImporting: ["Song One"],
            everythingElseIsSaved: true, phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(accepted.needsAsking)
        #expect(!again.needsAsking)
    }

    /// A take whose save failed as quitting ended it is more than was
    /// accepted: asked, with no Cancel.
    @Test func moreLostAsQuittingEndedThingsIsAsked() {
        // Arrange
        let accepted = LeavingQuestion(
            .quitting, songsImporting: ["Song One"], everythingElseIsSaved: true)

        // Act
        let again = LeavingQuestion(
            .quitting, notSaved: notSaved, songsImporting: ["Song One"],
            everythingElseIsSaved: true, phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(again.needsAsking)
        #expect(again.choices.map(\.title) == ["Try Again", "Quit Anyway"])
    }

    /// The failed save of each song's speed, as the failure it is.
    private static let speedSaves = ["Song A": UUID(), "Song B": UUID()]

    /// The saves of `songs` that failed, said as `couldnt` ("Still
    /// couldn't") says them.
    private static func speed(of songs: [String], _ couldnt: String) -> LeavingQuestion.Lost {
        let named = songs.map { "\($0)'s speed" }
        return LeavingQuestion.Lost(
            "\(couldnt) save \(named.formatted(.list(type: .and))). If you quit now, these "
                + "changes are lost.",
            ids: Set(songs.compactMap { speedSaves[$0] }))
    }

    /// A loss the person accepted, said again "Still" once tried again
    /// after quitting ended things, and with everything else now known to
    /// be saved, isn't asked about again.
    @Test func aLossSaidAgainAfterQuittingEndedThingsIsntAskedAgain() {
        // Arrange: the drive didn't answer the first time
        let accepted = LeavingQuestion(
            .quitting, notSaved: Self.speed(of: ["Song A"], "Couldn't"),
            everythingElseIsSaved: false)

        // Act
        let again = LeavingQuestion(
            .quitting, notSaved: Self.speed(of: ["Song A"], "Still couldn't"),
            everythingElseIsSaved: true, phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(accepted.needsAsking)
        #expect(!again.needsAsking)
    }

    /// Fewer saves lost than the person accepted, some saved once tried
    /// again, isn't asked about again.
    @Test func aLossThatShrankAfterQuittingEndedThingsIsntAskedAgain() {
        // Arrange
        let accepted = LeavingQuestion(
            .quitting, notSaved: Self.speed(of: ["Song A", "Song B"], "Couldn't"),
            everythingElseIsSaved: true)

        // Act
        let again = LeavingQuestion(
            .quitting, notSaved: Self.speed(of: ["Song B"], "Still couldn't"),
            everythingElseIsSaved: true, phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(!again.needsAsking)
    }

    /// A save lost that the person didn't accept is asked about, though
    /// it is said in one sentence with one they did.
    @Test func anotherSaveLostAfterQuittingEndedThingsIsAsked() {
        // Arrange
        let accepted = LeavingQuestion(
            .quitting, notSaved: Self.speed(of: ["Song A"], "Couldn't"),
            everythingElseIsSaved: true)

        // Act
        let again = LeavingQuestion(
            .quitting, notSaved: Self.speed(of: ["Song A", "Song B"], "Still couldn't"),
            everythingElseIsSaved: true, phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(again.needsAsking)
    }

    /// The person accepted a loss with everything else saved; a drive
    /// that no longer answers may have lost more, so it is asked.
    @Test func aDriveThatStoppedAnsweringAfterQuittingEndedThingsIsAsked() {
        // Arrange
        let accepted = LeavingQuestion(
            .quitting, notSaved: Self.speed(of: ["Song A"], "Couldn't"),
            everythingElseIsSaved: true)

        // Act
        let again = LeavingQuestion(
            .quitting, notSaved: Self.speed(of: ["Song A"], "Still couldn't"),
            everythingElseIsSaved: false, phase: .afterEnding(accepted: accepted))

        // Assert
        #expect(again.needsAsking)
    }
}

/// Takes waiting for their songs in the Trash.
extension QuitQuestionTests {
    private static let takesInTheTrashSaid = [
        TakesWaiting(
            songs: ["Harbor Road"], title: "A take waits for its song in the Trash",
            said: "If you quit now, the take recorded along with Harbor Road leaves PracticeKit "
                + "for good: its recording stays in the song's folder, in the Trash, but can't be "
                + "listed again. Put Harbor Road back from the sidebar's Trash first, and it's "
                + "listed."),
        TakesWaiting(
            songs: ["Harbor Road", "Night Drive"],
            title: "Two takes wait for their songs in the Trash",
            said: "If you quit now, the takes recorded along with Harbor Road and Night Drive "
                + "leave PracticeKit for good: their recordings stay in their songs' folders, in "
                + "the Trash, but can't be listed again. Put Harbor Road and Night Drive back "
                + "from the sidebar's Trash first, and they're listed."),
    ]

    /// A take saved as its song went to the Trash waits, while the app
    /// runs, for the song to come back: quitting loses its row for good,
    /// so Quit asks, naming the song, with Cancel first, as putting the
    /// song back from the sidebar's Trash lists it.
    @Test(arguments: takesInTheTrashSaid)
    func takesWaitingForTheirSongsInTheTrashAreAskedWithCancelFirst(waiting: TakesWaiting) {
        // Arrange
        let question = LeavingQuestion(
            .quitting,
            takesWaitingForSongs: Dictionary(
                uniqueKeysWithValues: waiting.songs.map { (UUID(), $0) }),
            everythingElseIsSaved: true)

        // Act
        let choices = question.choices

        // Assert
        #expect(question.needsAsking)
        #expect(question.title == waiting.title)
        #expect(question.text == waiting.said + "\n\nEverything else is saved.")
        #expect(choices.map(\.title) == ["Cancel", "Quit Anyway"])
        #expect(choices.map(\.answer) == [.stay, .leave])
    }
}
