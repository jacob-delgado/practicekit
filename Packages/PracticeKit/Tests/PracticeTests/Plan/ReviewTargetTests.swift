import Practice
import Testing
import Theory

struct ReviewTargetTests {
    private static let aMinor = ScaleStep(
        Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))

    @Test func theSongPracticedLastIsReviewed() {
        // Act
        let review = ReviewTarget(
            recentSongs: ["Song B", "Song A", "Song C"], todaysSong: "Song A",
            lastPassedScale: Self.aMinor)

        // Assert
        #expect(review == .song(path: "Song B"))
    }

    @Test func todaysSongIsPassedOverForAnother() {
        // Act
        let review = ReviewTarget(
            recentSongs: ["Song A", "Song C"], todaysSong: "Song A", lastPassedScale: nil)

        // Assert
        #expect(review == .song(path: "Song C"))
    }

    @Test func withNoOtherSongTheScalePassedLastIsReviewed() {
        // Act
        let review = ReviewTarget(
            recentSongs: ["Song A"], todaysSong: "Song A", lastPassedScale: Self.aMinor)

        // Assert
        #expect(review == .scale(Self.aMinor))
        #expect(review?.item == .scale(id: Self.aMinor.id))
    }

    @Test func withNothingLearnedBeforeTodaysWholeSongIsReviewed() {
        // Act
        let review = ReviewTarget(recentSongs: [], todaysSong: "Song A", lastPassedScale: nil)

        // Assert
        #expect(review == .song(path: "Song A"))
        #expect(review?.item == .song(path: "Song A"))
    }

    @Test func withNothingAtAllThereIsNoReview() {
        // Act & Assert
        #expect(ReviewTarget(recentSongs: [], todaysSong: nil, lastPassedScale: nil) == nil)
    }
}
