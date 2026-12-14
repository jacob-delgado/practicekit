import Foundation
import Reports
import Testing

/// What the review window says when its copy of the reply sent before
/// can't be gone on from: this Mac's copy is the trouble, the reply sent
/// is as it was, and what that means for what is sent next.
struct DraftProblemTests {
    private static let unaffected: String =
        "The reply Sam has isn't affected, but comments you send again may show up twice for Sam."
    private static let notRead: String =
        "This Mac couldn't read its copy of the reply you sent Sam before. " + unaffected
    private static let damaged: String =
        "This Mac's copy of the reply you sent Sam before is damaged. " + unaffected
        + " The damaged copy is kept, set aside."
    private static let newerVersion: String =
        "This Mac's copy of the reply you sent Sam before was kept by a newer PracticeKit, so it "
        + "can't be changed here. " + unaffected + " Update PracticeKit to go on from it."
    private static let cases: [(ReviewModel.DraftProblem, String)] = [
        (.notRead, notRead),
        (.damaged(keptAs: URL(filePath: "/Replies/Sam.damaged.json")), damaged),
        (.newerVersion, newerVersion),
    ]

    @Test(arguments: cases)
    func aCopyHereThatCantBeGoneOnFromSaysTheReplySentIsUnaffected(
        problem: ReviewModel.DraftProblem, said: String
    ) {
        // Act
        let sentence = problem.sentence(sentTo: "Sam")

        // Assert
        #expect(sentence == said)
    }

    @Test func aReplyNotKeptHereSaysWhatOpeningTheReportAgainMisses() {
        // Arrange
        let problem = ReviewModel.DraftProblem.notKept(ReplyDraft())

        // Act
        let sentence = problem.sentence(sentTo: "Sam")

        // Assert
        #expect(
            sentence
                == "Your reply was sent, but this Mac couldn't keep its copy to go on from when "
                + "you open Sam's report again.")
    }
}
