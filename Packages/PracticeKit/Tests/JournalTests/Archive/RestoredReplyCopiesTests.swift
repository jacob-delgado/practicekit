import Foundation
import Journal
import Testing

/// A restore keeps the later of two copies of a reply's item, as taking
/// in a reply does: the one from the reply sent later, a take-back
/// included, and of the same reply's, the one the person answered.
@MainActor
struct RestoredReplyCopiesTests {
    private static let tuesday = Date(timeIntervalSince1970: 1_796_126_400)
    private static let wednesday = tuesday + 86_400

    /// What a reply can do to an item already taken in.
    enum Change: CaseIterable, Sendable {
        case edited, takenBack
    }

    /// How the person answered a suggested goal.
    enum Answer: CaseIterable, Sendable {
        case accepted, declined
    }

    /// Sam's journal with a comment and a goal from a reply sent on
    /// Tuesday, and a backup of it then.
    @MainActor
    private struct Replied {
        let journal: Journal
        let sam: Person
        let comment: UUID
        let goal: UUID
        let onTuesday: JournalArchive

        init() throws {
            journal = try Journal(url: nil)
            sam = try journal.addPerson(named: "Sam", role: .student)
            comment = UUID()
            goal = UUID()
            try journal.receive(
                ReportComment(
                    id: comment, personID: sam.id, author: "Ms. Lee", text: "Lovely tone",
                    receivedAt: RestoredReplyCopiesTests.tuesday),
                sentAt: RestoredReplyCopiesTests.tuesday)
            try journal.receive(
                Self.goal(goal, for: sam, "Slow chorus"), sentAt: RestoredReplyCopiesTests.tuesday)
            onTuesday = try journal.archive()
        }

        static func goal(_ id: UUID, for sam: Person, _ text: String) -> ReportSuggestion {
            let goal = ReportSuggestion(id: id, personID: sam.id, author: "Ms. Lee", kind: .goal)
            goal.text = text
            return goal
        }

        /// The comment and the goal as a reply sent on Wednesday has them.
        func change(_ change: Change) throws {
            let wednesday = RestoredReplyCopiesTests.wednesday
            switch change {
            case .edited:
                try journal.receive(
                    ReportComment(
                        id: comment, personID: sam.id, author: "Ms. Lee", text: "Even rhythm",
                        receivedAt: wednesday),
                    sentAt: wednesday)
                try journal.receive(Self.goal(goal, for: sam, "Slow verse"), sentAt: wednesday)
            case .takenBack:
                try journal.takeBack(comment, sentAt: wednesday, for: sam.id)
                try journal.takeBack(goal, sentAt: wednesday, for: sam.id)
            }
        }

        /// Answers the goal waiting, as `answer`.
        func answerTheGoal(_ answer: Answer) throws {
            let goal = try #require(try journal.pendingSuggestions(for: sam).first)
            switch answer {
            case .accepted: try journal.accept(goal, for: sam, at: RestoredReplyCopiesTests.tuesday)
            case .declined: try journal.decline(goal)
            }
        }

        /// What `journal` holds of the reply for Sam: the comment's words
        /// and the goal waiting, by its words.
        func held(in journal: Journal) throws -> [String] {
            let sam = try #require(try journal.people().first { $0.id == self.sam.id })
            return try journal.comments(for: sam).map(\.text)
                + journal.pendingSuggestions(for: sam).map(\.text)
        }
    }

    /// What Wednesday's reply leaves Sam with.
    private static func expected(after change: Change) -> [String] {
        switch change {
        case .edited: ["Even rhythm", "Slow verse"]
        case .takenBack: []
        }
    }

    @Test(arguments: Change.allCases)
    func anEarlierBackupLeavesWhatALaterReplyDid(_ change: Change) throws {
        // Arrange: Tuesday's backup, then Wednesday's reply taken in
        let replied = try Replied()
        try replied.change(change)

        // Act
        try replied.journal.restore(replied.onTuesday)

        // Assert
        #expect(try replied.held(in: replied.journal) == Self.expected(after: change))
    }

    @Test(arguments: Change.allCases)
    func aLaterBackupBringsWhatALaterReplyDid(_ change: Change) throws {
        // Arrange: a journal restored from Tuesday's backup, and a backup
        // made after Wednesday's reply was taken in
        let replied = try Replied()
        let restored = try Journal(url: nil)
        try restored.restore(replied.onTuesday)
        try replied.change(change)

        // Act
        try restored.restore(try replied.journal.archive())

        // Assert
        #expect(try replied.held(in: restored) == Self.expected(after: change))
    }

    @Test func aRestoreSaysApartTheItemsATakeBackRemoved() throws {
        // Arrange: a journal restored from Tuesday's backup, then a backup
        // made after Wednesday's reply took the comment and the goal back
        let replied = try Replied()
        let restored = try Journal(url: nil)
        try restored.restore(replied.onTuesday)
        try replied.change(.takenBack)

        // Act
        let result = try restored.restore(try replied.journal.archive())

        // Assert: the two removed, said apart
        #expect(result.takenBack == 2)
    }

    @Test func aGoalAnsweredInTheBackupIsAnsweredOverTheSameReplyWaiting() throws {
        // Arrange: a journal restored from Tuesday's backup, the goal
        // waiting there; the goal then declined, and backed up
        let replied = try Replied()
        let restored = try Journal(url: nil)
        try restored.restore(replied.onTuesday)
        let goal = try #require(try replied.journal.pendingSuggestions(for: replied.sam).first)
        try replied.journal.decline(goal)

        // Act
        try restored.restore(try replied.journal.archive())

        // Assert: declined, no longer waiting
        #expect(try replied.held(in: restored) == ["Lovely tone"])
    }

    /// A later reply that sends the goal again unchanged asks nothing new,
    /// so a backup holding it still waiting leaves the answer given here.
    @Test(arguments: Answer.allCases)
    func aGoalAnsweredHereStaysAnsweredOverALaterCopyUnchanged(_ answer: Answer) throws {
        // Arrange: the goal answered here; elsewhere, Tuesday's backup
        // restored, then Wednesday's reply sending the goal unchanged,
        // waiting there, and backed up
        let replied = try Replied()
        try replied.answerTheGoal(answer)
        let elsewhere = try Journal(url: nil)
        try elsewhere.restore(replied.onTuesday)
        let sam = try #require(try elsewhere.people().first)
        try elsewhere.receive(
            Replied.goal(replied.goal, for: sam, "Slow chorus"),
            sentAt: RestoredReplyCopiesTests.wednesday)

        // Act
        try replied.journal.restore(try elsewhere.archive())

        // Assert: answered still, not offered again
        #expect(try replied.held(in: replied.journal) == ["Lovely tone"])
    }
}
