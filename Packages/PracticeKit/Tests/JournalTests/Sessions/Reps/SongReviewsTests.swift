import Foundation
import Journal
import PracticeVocabulary
import Testing

private let songA = SongID()
private let songB = SongID()
private let songC = SongID()
private let songD = SongID()

/// How a person's runs through one song went lately, read from that
/// song's run throughs newest first: what Today orders reviews by, and a
/// session's review starts from.
@MainActor
struct SongReviewsTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)
    private static let day: TimeInterval = 86_400
    private static let clean = ReviewRun.Rating(kind: .review, ending: .clean)
    private static let stopped = ReviewRun.Rating(kind: .review, ending: .stopped)

    /// `person`'s review of `song` on day `days`, its run through kept as
    /// `rating`.
    private static func review(
        _ song: SongID, _ rating: ReviewRun.Rating, by person: Person, day days: Double,
        in journal: Journal
    ) throws {
        let start = monday + days * day
        let session = try journal.startSession(
            for: person, song: song,
            steps: [SessionStep.Plan(step: .review, minutes: 10, item: .song(song))], at: start)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: rating.ending == .clean, coldRun: false, tempo: .song(atBPM: 90), in: step,
            at: start + 60)
        try journal.keepRunThrough(rating, ofRunAt: start + 60, in: step)
    }

    @Test func theLatestWholeReviewsSayWhenAndHowManyStoppedInARow() throws {
        // Arrange: Sam's reviews of Song A, clean, then stopped twice, then
        // a play-through of it that stopped; Alex's and Song B's stopped
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try Self.review(songA, Self.clean, by: sam, day: 1, in: journal)
        try Self.review(songA, Self.stopped, by: sam, day: 2, in: journal)
        try Self.review(songA, Self.stopped, by: sam, day: 3, in: journal)
        let playThrough = ReviewRun.Rating(kind: .playThrough, ending: .stopped)
        try Self.review(songA, playThrough, by: sam, day: 4, in: journal)
        try Self.review(songA, Self.stopped, by: alex, day: 4, in: journal)
        try Self.review(songB, Self.stopped, by: sam, day: 4, in: journal)

        // Act
        let reviews = try journal.reviews(
            ofSong: songA, for: sam, since: nil, before: Self.monday + 5 * Self.day)

        // Assert
        #expect(reviews.latest?.kind == .playThrough)
        #expect(reviews.latest?.playedAt == Self.monday + 4 * Self.day + 60)
        #expect(reviews.lastReviewed == Self.monday + 3 * Self.day + 60)
        #expect(reviews.stoppedInARow == 2)
    }

    @Test func reviewsBeforeTheSongWasLearnedOrAfterTheDateDontCount() throws {
        // Arrange: stopped on days 1, 2 and 4; learned on day 1.5, asked
        // on day 3
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for day in [1.0, 2, 4] {
            try Self.review(songA, Self.stopped, by: sam, day: day, in: journal)
        }

        // Act
        let reviews = try journal.reviews(
            ofSong: songA, for: sam, since: Self.monday + 1.5 * Self.day,
            before: Self.monday + 3 * Self.day)

        // Assert
        #expect(reviews.latest?.playedAt == Self.monday + 2 * Self.day + 60)
        #expect(reviews.lastReviewed == Self.monday + 2 * Self.day + 60)
        #expect(reviews.stoppedInARow == 1)
    }

    @Test func aSongLearnedSinceItsLastReviewIsNotReviewedYet() throws {
        // Arrange: stopped on day 1, learned again on day 3
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.review(songA, Self.stopped, by: sam, day: 1, in: journal)

        // Act
        let reviews = try journal.reviews(
            ofSong: songA, for: sam, since: Self.monday + 3 * Self.day,
            before: Self.monday + 4 * Self.day)

        // Assert
        #expect(reviews.lastReviewed == nil)
        #expect(reviews.stoppedInARow == 0)
    }

    @Test func aSongMovedBackIntoCanPlayCountsItsReviewsFromThen() throws {
        // Arrange: Able to Play on day 0.5, stopped on days 1 and 2; back
        // to Working On on day 2.5, stopped on day 3; Able to Play again
        // on day 3.5, stopped on day 4
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (status, day) in [(SongProgress.Status.ableToPlay, 0.5), (.workingOn, 2.5)] {
            try journal.setStatus(status, of: songA, for: sam, at: Self.monday + day * Self.day)
        }
        for day in [1.0, 2, 3] {
            try Self.review(songA, Self.stopped, by: sam, day: day, in: journal)
        }
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.monday + 3.5 * Self.day)
        try Self.review(songA, Self.stopped, by: sam, day: 4, in: journal)

        // Act
        let reviews = try journal.reviews(
            ofSong: songA, for: sam, since: try journal.canPlayDate(of: songA, for: sam),
            before: Self.monday + 5 * Self.day)

        // Assert: day 4's alone
        #expect(reviews.lastReviewed == Self.monday + 4 * Self.day + 60)
        #expect(reviews.stoppedInARow == 1)
    }

    @Test func stopsInARowAreCountedHoweverMany() throws {
        // Arrange: one clean review, then twelve that stopped
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.review(songA, Self.clean, by: sam, day: 0, in: journal)
        for day in 1...12 {
            try Self.review(songA, Self.stopped, by: sam, day: Double(day), in: journal)
        }

        // Act
        let reviews = try journal.reviews(
            ofSong: songA, for: sam, since: nil, before: Self.monday + 20 * Self.day)

        // Assert
        #expect(reviews.stoppedInARow == 12)
    }

    @Test func aSongNeverReviewedHasNone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.review(songB, Self.clean, by: sam, day: 1, in: journal)

        // Act
        let reviews = try journal.reviews(
            ofSong: songA, for: sam, since: nil, before: Self.monday + 5 * Self.day)

        // Assert
        #expect(reviews == SongReviews(latest: nil, lastReviewed: nil, stoppedInARow: 0))
    }

    @Test func aSongsRunsInADayAreReadOldestFirst() throws {
        // Arrange: Song A reviewed on days 1, 2 (twice) and 3
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for day in [1.0, 2.25, 2.5, 3] {
            try Self.review(songA, Self.stopped, by: sam, day: day, in: journal)
        }

        // Act
        let runs = try journal.reviewRuns(
            ofSong: songA, for: sam,
            in: DateInterval(start: Self.monday + 2 * Self.day, duration: Self.day))

        // Assert
        #expect(
            runs.map(\.playedAt) == [
                Self.monday + 2.25 * Self.day + 60, Self.monday + 2.5 * Self.day + 60,
            ])
    }

    @Test func eachLearnedSongsWholeReviewsAreItsOwnReadsInOneRead() throws {
        // Arrange: Sam reviews Songs A and B in turn, A stopping twice at
        // the end; Song C was learned on day 9 and last reviewed before;
        // Song D never; Alex's review of D stopped
        let journal = try Journal.inMemory(knowing: songA, songB, songC, songD)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try Self.review(songC, Self.stopped, by: sam, day: 0, in: journal)
        for day in 1...8 {
            let song = day.isMultiple(of: 2) ? songA : songB
            let rating = day >= 7 && song == songA ? Self.stopped : Self.clean
            try Self.review(song, rating, by: sam, day: Double(day), in: journal)
            try Self.review(song, Self.stopped, by: sam, day: Double(day) + 0.5, in: journal)
        }
        try Self.review(songD, Self.stopped, by: alex, day: 8, in: journal)
        let learned: [SongID: Date?] = [
            songA: Self.monday, songB: nil, songC: Self.monday + 9 * Self.day, songD: nil,
        ]
        let date = Self.monday + 10 * Self.day

        // Act
        let whole = try journal.wholeReviews(ofSongs: learned, for: sam, before: date)

        // Assert
        for (song, since) in learned {
            let alone = try journal.reviews(ofSong: song, for: sam, since: since, before: date)
            #expect(
                whole[song]
                    == WholeReviews(
                        lastReviewed: alone.lastReviewed, stoppedInARow: alone.stoppedInARow))
        }
        #expect(whole[songA]?.stoppedInARow == 3)
        #expect(whole[songC] == WholeReviews(lastReviewed: nil, stoppedInARow: 0))
    }
}
