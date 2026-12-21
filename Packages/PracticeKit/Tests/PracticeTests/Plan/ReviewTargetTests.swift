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
/// The song "Song D" names in these tests.
private let songD = SongID()

struct ReviewTargetTests {
    private static func day(_ number: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(number) * 86_400)
    }

    @Test func aSongThePersonCanPlayIsReviewedBeforeOneStillBeingLearned() {
        // Arrange
        let learned = [ReviewTarget.LearnedSong(song: songB, lastReviewed: Self.day(1))]

        // Act
        let reviews = ReviewTarget.inOrder(
            learned: learned, recentSongs: [songC, songB, songA], todaysSong: songA)

        // Assert
        #expect(reviews.first == ReviewTarget(song: songB, kind: .review))
    }

    @Test func theLearnedSongReviewedLongestAgoComesFirst() {
        // Arrange
        let learned = [
            ReviewTarget.LearnedSong(song: songB, lastReviewed: Self.day(5)),
            ReviewTarget.LearnedSong(song: songC, lastReviewed: Self.day(2)),
            ReviewTarget.LearnedSong(song: songD, lastReviewed: nil),
        ]

        // Act
        let reviews = ReviewTarget.inOrder(learned: learned, recentSongs: [], todaysSong: nil)

        // Assert
        #expect(reviews.map(\.song) == [songD, songC, songB])
        #expect(reviews.allSatisfy { $0.kind == .review })
    }

    @Test func aLearnedSongStoppedInItsLastReviewComesBack() {
        // Arrange
        let learned = [
            ReviewTarget.LearnedSong(song: songB, lastReviewed: Self.day(1)),
            ReviewTarget.LearnedSong(
                song: songC, lastReviewed: Self.day(5), stoppedInARow: 1),
        ]

        // Act
        let reviews = ReviewTarget.inOrder(learned: learned, recentSongs: [], todaysSong: nil)

        // Assert
        #expect(reviews.map(\.song) == [songC, songB])
    }

    @Test func withNoLearnedSongTheOthersPracticedLastArePlayThroughs() {
        // Act
        let reviews = ReviewTarget.inOrder(
            learned: [], recentSongs: [songB, songA, songC], todaysSong: songA)

        // Assert
        #expect(
            reviews == [
                ReviewTarget(song: songB, kind: .playThrough),
                ReviewTarget(song: songC, kind: .playThrough),
                ReviewTarget(song: songA, kind: .playThrough),
            ])
    }

    @Test func todaysSongComesLastAsAPlayThroughEvenWhenLearned() {
        // Arrange
        let learned = [ReviewTarget.LearnedSong(song: songA, lastReviewed: nil)]

        // Act
        let reviews = ReviewTarget.inOrder(
            learned: learned, recentSongs: [songA], todaysSong: songA)

        // Assert
        #expect(reviews == [ReviewTarget(song: songA, kind: .playThrough)])
        #expect(reviews.first?.item == .song(songA))
    }

    @Test func withNoSongAtAllThereIsNoReview() {
        // Act & Assert
        #expect(ReviewTarget.inOrder(learned: [], recentSongs: [], todaysSong: nil).isEmpty)
    }

    @Test(arguments: [(0, false), (1, false), (2, true), (3, true)])
    func aLearnedSongStoppedTwiceInARowIsFading(stops: Int, fading: Bool) {
        // Arrange
        let song = ReviewTarget.LearnedSong(
            song: songB, lastReviewed: Self.day(1), stoppedInARow: stops)

        // Act & Assert
        #expect(song.isFading(rules: PracticeRules()) == fading)
    }
}
