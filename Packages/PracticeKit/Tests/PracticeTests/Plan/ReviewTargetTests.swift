import Foundation
import Practice
import Testing

struct ReviewTargetTests {
    private static func day(_ number: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(number) * 86_400)
    }

    @Test func aSongThePersonCanPlayIsReviewedBeforeOneStillBeingLearned() {
        // Arrange
        let learned = [ReviewTarget.LearnedSong(path: "Song B", lastReviewed: Self.day(1))]

        // Act
        let reviews = ReviewTarget.inOrder(
            learned: learned, recentSongs: ["Song C", "Song B", "Song A"], todaysSong: "Song A")

        // Assert
        #expect(reviews.first == ReviewTarget(path: "Song B", kind: .review))
    }

    @Test func theLearnedSongReviewedLongestAgoComesFirst() {
        // Arrange
        let learned = [
            ReviewTarget.LearnedSong(path: "Song B", lastReviewed: Self.day(5)),
            ReviewTarget.LearnedSong(path: "Song C", lastReviewed: Self.day(2)),
            ReviewTarget.LearnedSong(path: "Song D", lastReviewed: nil),
        ]

        // Act
        let reviews = ReviewTarget.inOrder(learned: learned, recentSongs: [], todaysSong: nil)

        // Assert
        #expect(reviews.map(\.path) == ["Song D", "Song C", "Song B"])
        #expect(reviews.allSatisfy { $0.kind == .review })
    }

    @Test func aLearnedSongStoppedInItsLastReviewComesBack() {
        // Arrange
        let learned = [
            ReviewTarget.LearnedSong(path: "Song B", lastReviewed: Self.day(1)),
            ReviewTarget.LearnedSong(
                path: "Song C", lastReviewed: Self.day(5), stoppedLastTime: true),
        ]

        // Act
        let reviews = ReviewTarget.inOrder(learned: learned, recentSongs: [], todaysSong: nil)

        // Assert
        #expect(reviews.map(\.path) == ["Song C", "Song B"])
    }

    @Test func withNoLearnedSongTheOthersPracticedLastArePlayThroughs() {
        // Act
        let reviews = ReviewTarget.inOrder(
            learned: [], recentSongs: ["Song B", "Song A", "Song C"], todaysSong: "Song A")

        // Assert
        #expect(
            reviews == [
                ReviewTarget(path: "Song B", kind: .playThrough),
                ReviewTarget(path: "Song C", kind: .playThrough),
                ReviewTarget(path: "Song A", kind: .playThrough),
            ])
    }

    @Test func todaysSongComesLastAsAPlayThroughEvenWhenLearned() {
        // Arrange
        let learned = [ReviewTarget.LearnedSong(path: "Song A", lastReviewed: nil)]

        // Act
        let reviews = ReviewTarget.inOrder(
            learned: learned, recentSongs: ["Song A"], todaysSong: "Song A")

        // Assert
        #expect(reviews == [ReviewTarget(path: "Song A", kind: .playThrough)])
        #expect(reviews.first?.item == .song(path: "Song A"))
    }

    @Test func withNoSongAtAllThereIsNoReview() {
        // Act & Assert
        #expect(ReviewTarget.inOrder(learned: [], recentSongs: [], todaysSong: nil).isEmpty)
    }

    @Test func aLearnedSongTakesItsLastReviewFromItsRuns() {
        // Arrange: Song B stopped, then kept going; Song C stopped last
        let runs = [
            ReviewTarget.Run(path: "Song B", playedAt: Self.day(1), stopped: true),
            ReviewTarget.Run(path: "Song C", playedAt: Self.day(2), stopped: true),
            ReviewTarget.Run(path: "Song B", playedAt: Self.day(3), stopped: false),
        ]

        // Act
        let songB = ReviewTarget.LearnedSong(path: "Song B", runs: runs)
        let songC = ReviewTarget.LearnedSong(path: "Song C", runs: runs)
        let songD = ReviewTarget.LearnedSong(path: "Song D", runs: runs)

        // Assert
        #expect(songB == ReviewTarget.LearnedSong(path: "Song B", lastReviewed: Self.day(3)))
        #expect(
            songC
                == ReviewTarget.LearnedSong(
                    path: "Song C", lastReviewed: Self.day(2), stoppedLastTime: true))
        #expect(songD == ReviewTarget.LearnedSong(path: "Song D", lastReviewed: nil))
    }
}
