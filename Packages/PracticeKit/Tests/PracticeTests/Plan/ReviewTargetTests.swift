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
                path: "Song C", lastReviewed: Self.day(5), stoppedInARow: 1),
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
                    path: "Song C", lastReviewed: Self.day(2), stoppedInARow: 1))
        #expect(songD == ReviewTarget.LearnedSong(path: "Song D", lastReviewed: nil))
    }

    @Test func aLearnedSongCountsItsLatestReviewsThatStoppedInARow() {
        // Arrange: Song B stopped, kept going, then stopped twice
        let runs = [
            ReviewTarget.Run(path: "Song B", playedAt: Self.day(1), stopped: true),
            ReviewTarget.Run(path: "Song B", playedAt: Self.day(2), stopped: false),
            ReviewTarget.Run(path: "Song B", playedAt: Self.day(4), stopped: true),
            ReviewTarget.Run(path: "Song C", playedAt: Self.day(5), stopped: false),
            ReviewTarget.Run(path: "Song B", playedAt: Self.day(3), stopped: true),
        ]

        // Act
        let songB = ReviewTarget.LearnedSong(path: "Song B", runs: runs)

        // Assert
        #expect(songB.stoppedInARow == 2)
        #expect(songB.lastReviewed == Self.day(4))
    }

    @Test func onlyTheReviewsSinceASongWasLearnedCount() {
        // Arrange: Song B stopped twice, was moved back to Working On, and
        // was learned again on day 3; then it stopped once
        let runs = [
            ReviewTarget.Run(path: "Song B", playedAt: Self.day(1), stopped: true),
            ReviewTarget.Run(path: "Song B", playedAt: Self.day(2), stopped: true),
            ReviewTarget.Run(path: "Song B", playedAt: Self.day(4), stopped: true),
        ]

        // Act
        let songB = ReviewTarget.LearnedSong(path: "Song B", runs: runs, learnedAt: Self.day(3))

        // Assert
        #expect(
            songB
                == ReviewTarget.LearnedSong(
                    path: "Song B", lastReviewed: Self.day(4), stoppedInARow: 1))
    }

    @Test func aSongLearnedSinceItsLastReviewIsNotReviewedYet() {
        // Arrange
        let runs = [ReviewTarget.Run(path: "Song B", playedAt: Self.day(1), stopped: true)]

        // Act
        let songB = ReviewTarget.LearnedSong(path: "Song B", runs: runs, learnedAt: Self.day(3))

        // Assert
        #expect(songB == ReviewTarget.LearnedSong(path: "Song B", lastReviewed: nil))
    }

    @Test(arguments: [(0, false), (1, false), (2, true), (3, true)])
    func aLearnedSongStoppedTwiceInARowIsSlipping(stops: Int, slipping: Bool) {
        // Arrange
        let song = ReviewTarget.LearnedSong(
            path: "Song B", lastReviewed: Self.day(1), stoppedInARow: stops)

        // Act & Assert
        #expect(song.isSlipping(rules: PracticeRules()) == slipping)
    }
}
