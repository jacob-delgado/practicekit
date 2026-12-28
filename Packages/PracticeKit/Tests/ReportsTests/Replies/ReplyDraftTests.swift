import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// A reply as the reviewer writes it, sent once or more.
@MainActor
struct ReplyDraftTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)
    private static let basketCase = SongID()
    /// The library holding Basket Case.
    private static let library: Set<SongID> = [basketCase]
    /// Basket Case as the report names it.
    private static let basketCaseInReport = PracticeReport.Song(
        id: basketCase, name: "Basket Case")

    /// A journal with Sam's session on Monday, on Basket Case, which they
    /// are working on, and the report on their week.
    @MainActor
    private struct Reported {
        let journal: Journal
        let sam: Person
        let report: PracticeReport

        init() throws {
            let monday = ReplyDraftTests.monday
            let song = ReplyDraftTests.basketCase
            journal = try Journal(storage: .inMemory)
            try journal.know(song, titled: "Basket Case")
            sam = try journal.addPerson(named: "Sam", role: .student)
            let session = try journal.startSession(
                for: sam, song: song, steps: [(.song, 10)], at: monday)
            try journal.finish(session, at: monday + 600, pausedSeconds: 0)
            try journal.setStatus(.workingOn, of: song, for: sam, at: monday)
            report = try PracticeReport.make(
                from: journal, for: sam, in: ReplyDraftTests.week)
        }
    }

    @Test func aReplySentTwiceIsTakenInOnce() throws {
        // Arrange: a comment on the session and on Monday, a goal and a
        // mark, sent, then sent again
        let reported = try Reported()
        let session = try #require(reported.report.sessions.first)
        var draft = ReplyDraft()
        draft[session: session.id] = "Nice and even"
        draft[day: Self.monday] = "Lovely tone"
        draft.suggestedGoals = [.init(day: Self.monday + 3 * 86_400, text: "Slow chorus")]
        draft.mark(Self.basketCaseInReport, as: "ableToPlay")
        let journal = reported.journal
        try draft.reply(to: reported.report, by: "Ms. Lee").takeIn(
            to: journal, songs: Self.library)

        // Act
        let added = try draft.reply(to: reported.report, by: "Ms. Lee").takeIn(
            to: journal, songs: Self.library)

        // Assert: each comment, the goal and the mark once
        #expect(added == .nothing)
        #expect(try journal.comments(for: reported.sam).count == 2)
        #expect(try journal.pendingSuggestions(for: reported.sam).count == 2)
    }

    @Test func aReplyWrittenWhileTheKeptOneWasUnreadableGoesOnFromIt() throws {
        // Arrange: a mark and a goal kept; another mark and goal written
        let report = try Reported().report
        var kept = ReplyDraft()
        kept.mark(Self.basketCaseInReport, as: "ableToPlay")
        kept.suggestedGoals = [.init(day: Self.monday + 86_400, text: "Slow chorus")]
        let keptMark = try #require(kept.reply(to: report, by: "Ms. Lee").marks.first)
        var written = ReplyDraft()
        written.mark(Self.basketCaseInReport, as: "fullyLearned")
        written.suggestedGoals = [.init(day: Self.monday + 86_400, text: "20 minutes")]

        // Act
        let reply = written.goingOn(from: kept).reply(to: report, by: "Ms. Lee")

        // Assert: the mark as written, under the identity it was sent with
        #expect(reply.marks.map(\.id) == [keptMark.id])
        #expect(reply.marks.map(\.status) == ["fullyLearned"])
        #expect(reply.suggestedGoals.map(\.text) == ["Slow chorus", "20 minutes"])
    }

    @Test func aBlankReplyGoingOnFromTheKeptOneIsIt() {
        // Arrange
        var kept = ReplyDraft()
        kept[day: Self.monday] = "Lovely tone"
        kept.mark(Self.basketCaseInReport, as: "ableToPlay")

        // Act
        let going = ReplyDraft().goingOn(from: kept)

        // Assert
        #expect(going == kept)
    }

    @Test func anEditedReplySentAgainBringsTheEdit() throws {
        // Arrange: a comment and a mark sent, then both changed
        let reported = try Reported()
        let journal = reported.journal
        var draft = ReplyDraft()
        draft[day: Self.monday] = "Lovely tone"
        draft.mark(Self.basketCaseInReport, as: "ableToPlay")
        try draft.reply(to: reported.report, by: "Ms. Lee", at: Self.monday + 86_400).takeIn(
            to: journal, songs: Self.library)
        draft[day: Self.monday] = "Lovely tone. Mind the bridge."
        draft.mark(Self.basketCaseInReport, as: "fullyLearned")

        // Act
        let changed = try draft.reply(
            to: reported.report, by: "Ms. Lee", at: Self.monday + 2 * 86_400
        ).takeIn(to: journal, songs: Self.library)

        // Assert: the latest send wins, each once, said as a change
        #expect(changed == .init(brought: 2, takenBack: 0))
        #expect(
            try journal.comments(for: reported.sam).map(\.text) == ["Lovely tone. Mind the bridge."]
        )
        #expect(try journal.pendingSuggestions(for: reported.sam).map(\.status) == [.fullyLearned])
    }

    @Test func aMarkAnsweredThenChangedIsOfferedAgain() throws {
        // Arrange: a mark sent and declined, then changed
        let reported = try Reported()
        let journal = reported.journal
        var draft = ReplyDraft()
        draft.mark(Self.basketCaseInReport, as: "ableToPlay")
        try draft.reply(to: reported.report, by: "Ms. Lee", at: Self.monday + 86_400).takeIn(
            to: journal, songs: Self.library)
        let declined = try #require(journal.pendingSuggestions(for: reported.sam).first)
        try journal.decline(declined)
        draft.mark(Self.basketCaseInReport, as: "fullyLearned")

        // Act
        try draft.reply(to: reported.report, by: "Ms. Lee", at: Self.monday + 2 * 86_400).takeIn(
            to: journal, songs: Self.library)

        // Assert: waiting for an answer again, as changed
        #expect(try journal.pendingSuggestions(for: reported.sam).map(\.status) == [.fullyLearned])
    }

    @Test func aMarkAnsweredIsNotOfferedAgainByTheSameReply() throws {
        // Arrange: a mark sent and accepted
        let reported = try Reported()
        let journal = reported.journal
        var draft = ReplyDraft()
        draft.mark(Self.basketCaseInReport, as: "ableToPlay")
        let reply = draft.reply(to: reported.report, by: "Ms. Lee")
        try reply.takeIn(to: journal, songs: Self.library)
        let accepted = try #require(journal.pendingSuggestions(for: reported.sam).first)
        try journal.accept(accepted, for: reported.sam)

        // Act
        let changed = try reply.takeIn(to: journal, songs: Self.library)

        // Assert
        #expect(changed == .nothing)
        #expect(try journal.pendingSuggestions(for: reported.sam).isEmpty)
    }

    @Test func anOlderReplyOpenedAgainKeepsTheNewer() throws {
        // Arrange: a comment and a mark sent, then both changed and sent
        // again, and the changed mark accepted
        let reported = try Reported()
        let journal = reported.journal
        var draft = ReplyDraft()
        draft[day: Self.monday] = "Lovely tone"
        draft.mark(Self.basketCaseInReport, as: "ableToPlay")
        let older = draft.reply(to: reported.report, by: "Ms. Lee", at: Self.monday + 86_400)
        try older.takeIn(to: journal, songs: Self.library)
        draft[day: Self.monday] = "Lovely tone. Mind the bridge."
        draft.mark(Self.basketCaseInReport, as: "fullyLearned")
        try draft.reply(to: reported.report, by: "Ms. Lee", at: Self.monday + 2 * 86_400).takeIn(
            to: journal, songs: Self.library)
        let accepted = try #require(journal.pendingSuggestions(for: reported.sam).first)
        try journal.accept(accepted, for: reported.sam)

        // Act
        let changed = try older.takeIn(to: journal, songs: Self.library)

        // Assert: the newer comment, and the mark still answered
        #expect(changed == .nothing)
        #expect(
            try journal.comments(for: reported.sam).map(\.text) == ["Lovely tone. Mind the bridge."]
        )
        #expect(try journal.pendingSuggestions(for: reported.sam).isEmpty)
    }

    /// The same reply opened again, or a newer one with the same mark, once
    /// another song of its title has joined the library: the mark names the
    /// song as before, the one the report practiced, so it is not a change.
    @Test(arguments: [0.0, 3_600])
    func aMarkDeclinedStaysDeclinedAfterASongOfItsTitleJoined(sentLater seconds: Double) throws {
        // Arrange: a mark sent and declined
        let reported = try Reported()
        let journal = reported.journal
        var draft = ReplyDraft()
        draft.mark(Self.basketCaseInReport, as: "ableToPlay")
        let sent = Self.monday + 86_400
        try draft.reply(to: reported.report, by: "Ms. Lee", at: sent).takeIn(
            to: journal, songs: Self.library)
        let declined = try #require(journal.pendingSuggestions(for: reported.sam).first)
        try journal.decline(declined)

        // Act: a cover of Basket Case added before it
        let changed = try draft.reply(to: reported.report, by: "Ms. Lee", at: sent + seconds)
            .takeIn(to: journal, songs: Self.library.union([SongID()]))

        // Assert
        #expect(changed == .nothing)
        #expect(try journal.pendingSuggestions(for: reported.sam).isEmpty)
    }

    @Test func aCommentWrittenOnKeepsItsIdentity() throws {
        // Arrange
        let report = try Reported().report
        var draft = ReplyDraft()
        draft.onAllTheDays = "A steady week"
        let before = draft.reply(to: report, by: "Ms. Lee").comments

        // Act
        draft.onAllTheDays = "A steady week. Well done."

        // Assert
        let after = draft.reply(to: report, by: "Ms. Lee").comments
        #expect(after.map(\.id) == before.map(\.id))
        #expect(after.map(\.text) == ["A steady week. Well done."])
    }

    @Test func blankCommentsAndMarksThatChangeNothingAreLeftOut() throws {
        // Arrange: a comment cleared, and Basket Case marked as it was
        let report = try Reported().report
        var draft = ReplyDraft()
        draft[day: Self.monday] = "Lovely"
        draft[day: Self.monday] = "  "
        draft.mark(Self.basketCaseInReport, as: "workingOn")

        // Act
        let reply = draft.reply(to: report, by: "Ms. Lee")

        // Assert
        #expect(reply.comments.isEmpty)
        #expect(reply.marks.isEmpty)
    }
}
