import Foundation
import Practice
import Testing

/// A long plan's review steps each play a different piece: the next of
/// the targets, in their order.
struct PlanTargetsTests {
    private static let song = SongFocus.whole(path: "Song A")
    private static let songB = ReviewTarget(path: "Song B", kind: .review)
    private static let songC = ReviewTarget(path: "Song C", kind: .review)

    @Test func eachReviewStepPlaysTheNextTarget() {
        // Arrange: two stretches with a review in each
        let steps: [PracticeStep] = [.song(Self.song), .review, .rest, .song(Self.song), .review]
        let targets = PlanTargets(reviews: [Self.songB, Self.songC])

        // Act
        let reviews = targets.reviewTargets(of: steps)

        // Assert
        #expect(reviews == [nil, Self.songB, nil, nil, Self.songC])
    }

    @Test func moreReviewsThanTargetsStartTheTargetsOver() {
        // Arrange
        let steps: [PracticeStep] = [.review, .rest, .review, .rest, .review]
        let targets = PlanTargets(reviews: [Self.songB, Self.songC])

        // Act
        let reviews = targets.reviewTargets(of: steps)

        // Assert
        #expect(reviews == [Self.songB, nil, Self.songC, nil, Self.songB])
    }

    @Test func aReviewWithNothingToPlayHasNoTarget() {
        // Arrange
        let steps: [PracticeStep] = [.song(Self.song), .review]

        // Act
        let reviews = PlanTargets().reviewTargets(of: steps)

        // Assert
        #expect(reviews == [nil, nil])
    }

    @Test func eachReviewStepIsKeptAsWhatItPlays() {
        // Arrange
        let steps: [PracticeStep] = [.song(Self.song), .review, .rest, .review]
        let targets = PlanTargets(reviews: [Self.songB, Self.songC])

        // Act
        let items = targets.items(of: steps)

        // Assert: the song's step is the session's, so kept as nothing
        #expect(items == [nil, Self.songB.item.key, nil, Self.songC.item.key])
    }
}
