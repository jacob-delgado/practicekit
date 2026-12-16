import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()
/// The song "Song C" names in these tests.
private let songC = SongID()

/// A long plan's review steps each play a different piece: the next of
/// the targets, in their order.
struct PlanTargetsTests {
    private static let song = SongFocus.whole(songA)
    private static let reviewB = ReviewTarget(song: songB, kind: .review)
    private static let reviewC = ReviewTarget(song: songC, kind: .review)

    @Test func eachReviewStepPlaysTheNextTarget() {
        // Arrange: two stretches with a review in each
        let steps: [PracticeStep] = [.song(Self.song), .review, .rest, .song(Self.song), .review]
        let targets = PlanTargets(reviews: [Self.reviewB, Self.reviewC])

        // Act
        let reviews = targets.reviewTargets(of: steps)

        // Assert
        #expect(reviews == [nil, Self.reviewB, nil, nil, Self.reviewC])
    }

    @Test func moreReviewsThanTargetsStartTheTargetsOver() {
        // Arrange
        let steps: [PracticeStep] = [.review, .rest, .review, .rest, .review]
        let targets = PlanTargets(reviews: [Self.reviewB, Self.reviewC])

        // Act
        let reviews = targets.reviewTargets(of: steps)

        // Assert
        #expect(reviews == [Self.reviewB, nil, Self.reviewC, nil, Self.reviewB])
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
        let targets = PlanTargets(reviews: [Self.reviewB, Self.reviewC])

        // Act
        let items = targets.items(of: steps)

        // Assert
        #expect(items == [.song(songA), Self.reviewB.item, nil, Self.reviewC.item])
    }
}
