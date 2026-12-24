import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// The song "Song A" names in these tests: each session's own.
private let songA = SongID()
/// The song "Song B" names in these tests: the one reviewed.
private let songB = SongID()
/// The song "Song C" names in these tests.
private let songC = SongID()

/// Each song's review facts, kept on its progress as its whole reviews
/// since it came into Can play go: ending a session counts its reviews
/// on from what was kept, and a song coming into Can play, a run through
/// rated again after its session ended or a review moved to another song
/// count them afresh. A Debug build fails a write that left them behind.
@MainActor
struct ReviewFactsTests {
    private static var noon: Date { DaySummaryFixture.noon }
    private static let hour: TimeInterval = 3_600

    /// Sam, Song B in Can play since the morning, before any session.
    private static func samWithSongBLearned(
        in journal: Journal
    ) throws -> Person {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: songB, for: sam, at: noon - 4 * hour)
        return sam
    }

    /// `person`'s session on Song A at `start` whose one step reviews
    /// `song`, its run played a minute in and rated `rating`; not rated
    /// yet with none.
    private static func review(
        _ song: SongID = songB, for person: Person, at start: Date, in journal: Journal,
        rated rating: ReviewRun.Rating?
    ) throws -> (session: PracticeSession, step: SessionStep) {
        let session = try journal.startSession(
            for: person, song: songA,
            steps: [SessionStep.Plan(step: .review, minutes: 5, item: .song(song))], at: start,
            calendar: DaySummaryFixture.calendar)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: rating?.ending == .clean, coldRun: false, tempo: .song(atBPM: 90), in: step,
            at: start + 60)
        if let rating { try journal.keepRunThrough(rating, ofRunAt: start + 60, in: step) }
        return (session, step)
    }

    /// A whole review of the song that ended `ending`.
    private static func whole(_ ending: ReviewRun.Ending) -> ReviewRun.Rating {
        ReviewRun.Rating(kind: .review, ending: ending)
    }

    /// Ends `session` ten minutes after it began.
    private static func end(_ session: PracticeSession, in journal: Journal) throws {
        try DaySummaryFixture.end(session, in: journal)
    }

    /// Whole reviews ended in turn, an hour apart, and what Song B keeps
    /// of them: the last, and how many of the latest stopped.
    struct Reviews: Sendable, CustomTestStringConvertible {
        let endings: [ReviewRun.Ending]
        let stoppedInARow: Int

        var testDescription: String { "\(endings) → \(stoppedInARow)" }
    }

    @Test(arguments: [
        Reviews(endings: [.keptGoing, .stopped, .stopped], stoppedInARow: 2),
        Reviews(endings: [.stopped, .stopped, .keptGoing], stoppedInARow: 0),
        Reviews(endings: [.stopped, .clean, .stopped], stoppedInARow: 1),
        Reviews(endings: [.stopped, .missed], stoppedInARow: 0),
    ])
    func eachSessionsEndCountsItsWholeReviewsOn(_ reviews: Reviews) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try Self.samWithSongBLearned(in: journal)
        var played: [Date] = []

        // Act
        for (index, ending) in reviews.endings.enumerated() {
            let start = Self.noon + Double(index) * Self.hour
            let (session, _) = try Self.review(
                for: sam, at: start, in: journal, rated: Self.whole(ending))
            try Self.end(session, in: journal)
            played.append(start + 60)
        }

        // Assert
        let kept = ReviewFacts(
            lastWholeReviewAt: played.last, stoppedInARow: reviews.stoppedInARow)
        #expect(try journal.reviewFacts(of: sam)[songB] == kept)
    }

    @Test func aCountFromScratchReadsPastItsFirstPage() throws {
        // Arrange: twenty-seven daily sessions, each reviewing Song B, the
        // oldest clean and every later one stopped, so a count from
        // scratch reads past its first page of twenty-five
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try Self.samWithSongBLearned(in: journal)
        var newest: (session: PracticeSession, step: SessionStep)?
        for day in 0..<27 {
            let reviewed = try Self.review(
                for: sam, at: Self.noon + Double(day) * 86_400, in: journal,
                rated: Self.whole(day == 0 ? .clean : .stopped))
            try Self.end(reviewed.session, in: journal)
            newest = reviewed
        }
        let last = try #require(newest)

        // Act: its run rated again once ended, which counts afresh
        try journal.keepRunThrough(
            Self.whole(.stopped), ofRunAt: last.session.startedAt + 60, in: last.step)

        // Assert: the twenty-six stopped, not the first page's twenty-five
        #expect(
            try journal.reviewFacts(of: sam)[songB]
                == ReviewFacts(
                    lastWholeReviewAt: last.session.startedAt + 60, stoppedInARow: 26))
    }

    @Test func aSessionEndedTwiceCountsItsReviewOnce() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try Self.samWithSongBLearned(in: journal)
        let (session, _) = try Self.review(
            for: sam, at: Self.noon, in: journal, rated: Self.whole(.stopped))
        try Self.end(session, in: journal)

        // Act
        #expect(throws: Journal.Failure.sessionEnded) { try Self.end(session, in: journal) }

        // Assert
        #expect(
            try journal.reviewFacts(of: sam)[songB]
                == ReviewFacts(lastWholeReviewAt: Self.noon + 60, stoppedInARow: 1))
    }

    @Test func aSongComingIntoCanPlayAgainCountsItsReviewsAfresh() throws {
        // Arrange: a stopped review, then Song B back to Working On
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try Self.samWithSongBLearned(in: journal)
        let (session, _) = try Self.review(
            for: sam, at: Self.noon, in: journal, rated: Self.whole(.stopped))
        try Self.end(session, in: journal)
        try journal.setStatus(.workingOn, of: songB, for: sam, at: Self.noon + Self.hour)

        // Act
        try journal.setStatus(.ableToPlay, of: songB, for: sam, at: Self.noon + 2 * Self.hour)

        // Assert
        #expect(try journal.reviewFacts(of: sam)[songB] == ReviewFacts.none)
    }

    @Test func aStatusBackDatedCountsTheReviewsAfterIt() throws {
        // Arrange: Song B reviewed, stopped, at noon and at two, before
        // Sam said they could play it
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.workingOn, of: songB, for: sam, at: Self.noon - Self.hour)
        for start in [Self.noon, Self.noon + 2 * Self.hour] {
            let (session, _) = try Self.review(
                for: sam, at: start, in: journal, rated: Self.whole(.stopped))
            try Self.end(session, in: journal)
        }

        // Act: Can play since one
        try journal.setStatus(.ableToPlay, of: songB, for: sam, at: Self.noon + Self.hour)

        // Assert: the review at two alone
        #expect(
            try journal.reviewFacts(of: sam)[songB]
                == ReviewFacts(lastWholeReviewAt: Self.noon + 2 * Self.hour + 60, stoppedInARow: 1))
    }

    @Test func aRunAtTheMomentTheSongCameIntoCanPlayCounts() throws {
        // Arrange: a stopped review whose session ended as its run was
        // played
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let (session, _) = try Self.review(
            for: sam, at: Self.noon, in: journal, rated: Self.whole(.stopped))
        try journal.end(
            session, as: .finished, at: Self.noon + 60,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: []))

        // Act: Can play from the moment it was played
        try journal.setStatus(.ableToPlay, of: songB, for: sam, at: Self.noon + 60)

        // Assert
        #expect(
            try journal.reviewFacts(of: sam)[songB]
                == ReviewFacts(lastWholeReviewAt: Self.noon + 60, stoppedInARow: 1))
    }

    @Test func aRunThroughRatedAgainAfterItsSessionEndedIsCountedAsRated() throws {
        // Arrange: a review that kept going, and its session ended
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try Self.samWithSongBLearned(in: journal)
        let (session, step) = try Self.review(
            for: sam, at: Self.noon, in: journal, rated: Self.whole(.keptGoing))
        try Self.end(session, in: journal)

        // Act: Try Again keeps that it stopped
        try journal.keepRunThrough(Self.whole(.stopped), ofRunAt: Self.noon + 60, in: step)

        // Assert
        #expect(
            try journal.reviewFacts(of: sam)[songB]
                == ReviewFacts(lastWholeReviewAt: Self.noon + 60, stoppedInARow: 1))
    }

    /// A run first rated after its session ended, as Try Again keeps a
    /// rating whose save failed, counts: the rating is a row its write
    /// inserts, which a fetch of its run in that write would drop on
    /// macOS 27.0.1's SwiftData.
    @Test func aRunThroughFirstRatedAfterItsSessionEndedIsCounted() throws {
        // Arrange: a review played, not rated yet, and its session ended
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try Self.samWithSongBLearned(in: journal)
        let (session, step) = try Self.review(for: sam, at: Self.noon, in: journal, rated: nil)
        try Self.end(session, in: journal)

        // Act: Try Again keeps that it stopped
        try journal.keepRunThrough(Self.whole(.stopped), ofRunAt: Self.noon + 60, in: step)

        // Assert
        #expect(
            try journal.reviewFacts(of: sam)[songB]
                == ReviewFacts(lastWholeReviewAt: Self.noon + 60, stoppedInARow: 1))
    }

    @Test func aRunOnceMoreAfterTheEndMovesNothing() throws {
        // Arrange: a stopped review, a rep after it, the session ended
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try Self.samWithSongBLearned(in: journal)
        let (session, step) = try Self.review(
            for: sam, at: Self.noon, in: journal, rated: Self.whole(.stopped))
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: step, at: Self.noon + 120)
        try Self.end(session, in: journal)

        // Act
        try journal.keepOnceMore(in: step)

        // Assert
        #expect(
            try journal.reviewFacts(of: sam)[songB]
                == ReviewFacts(lastWholeReviewAt: Self.noon + 60, stoppedInARow: 1))
    }

    @Test func aReviewMovedToAnotherSongAfterTheEndCountsBothAfresh() throws {
        // Arrange: Song B and Song C learned; B reviewed, stopped, and
        // the session ended
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try Self.samWithSongBLearned(in: journal)
        try journal.setStatus(.ableToPlay, of: songC, for: sam, at: Self.noon - Self.hour)
        let (session, _) = try Self.review(
            for: sam, at: Self.noon, in: journal, rated: Self.whole(.stopped))
        try Self.end(session, in: journal)

        // Act: the step changed to Song C after all, which leaves a step
        // with runs on no one item
        try journal.change(stepAt: 0, of: session, to: .song(songC))

        // Assert
        let facts = try journal.reviewFacts(of: sam)
        #expect(facts[songB] == ReviewFacts.none)
        #expect(facts[songC] == ReviewFacts.none)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aWriteIntoASessionWhoseReviewFactsWereLeftBehindFails() throws {
        // Arrange: Sam's stopped review of Song B, its count changed from
        // another context, which no journal write would do
        let folder = try TemporaryFolder()
        let samID: UUID
        do {
            let journal = try Journal(storage: .folder(folder.journal))
            try journal.know(songA, songB)
            let sam = try Self.samWithSongBLearned(in: journal)
            samID = sam.id
            let (session, _) = try Self.review(
                for: sam, at: Self.noon, in: journal, rated: Self.whole(.stopped))
            try Self.end(session, in: journal)
        }
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let progress = try #require(
            try other.fetch(FetchDescriptor<SongProgress>()).first { $0.songID == songB })
        progress.setValue(forKey: \.wholeReviewsStoppedInARow, to: 3)
        try other.save()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try #require(try journal.people().first)
        let session = try #require(
            try journal.sessions(for: sam, in: DaySummaryFixture.dayInterval).first)

        // Act & Assert: rating the session, which counts nothing
        #expect(
            throws: Journal.Failure.derivedFactsNotKept(
                "the review facts of person \(samID) on song \(songB.uuid)")
        ) {
            try journal.rate(session, feeling: .aboutRight, note: "")
        }
    }

    /// A way to break a song's review facts, and the rules that find it.
    enum Break: CaseIterable, Sendable, CustomTestStringConvertible {
        case countChanged, countWithNoReview

        var testDescription: String { "\(self)" }

        /// The rules that find it, in the order the check gives them.
        var rules: [String] {
            switch self {
            case .countChanged: ["derived SongProgress"]
            case .countWithNoReview: ["face SongProgress.reviews", "derived SongProgress"]
            }
        }

        /// Breaks Song B's progress in `context`.
        @MainActor
        func apply(in context: ModelContext) throws {
            let progress = try #require(
                try context.fetch(FetchDescriptor<SongProgress>()).first { $0.songID == songB })
            switch self {
            case .countChanged: progress.setValue(forKey: \.wholeReviewsStoppedInARow, to: 2)
            case .countWithNoReview:
                progress.setValue(forKey: \.lastWholeReviewAt, to: nil)
            }
        }
    }

    @Test(arguments: Break.allCases)
    func brokenReviewFactsAreFound(_ broken: Break) throws {
        // Arrange: Sam's stopped review of Song B, its facts broken
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        try journal.know(songA, songB)
        let sam = try Self.samWithSongBLearned(in: journal)
        let (session, _) = try Self.review(
            for: sam, at: Self.noon, in: journal, rated: Self.whole(.stopped))
        try Self.end(session, in: journal)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        try broken.apply(in: other)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == broken.rules)
    }
}

extension ReviewFactsTests {
    /// A rating whose write was rolled back, and never tried again,
    /// counts no review once its session ends: the review rated before it
    /// is the last.
    @Test func aRatingRolledBackCountsNoReview() throws {
        // Arrange: two reviews of Song B, the first rated clean, the
        // second's stopped rating refused
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(songA, songB)
        let sam = try Self.samWithSongBLearned(in: journal)
        let review = SessionStep.Plan(step: .review, minutes: 5, item: .song(songB))
        let session = try journal.startSession(
            for: sam, song: songA, steps: [review, review], at: Self.noon,
            calendar: DaySummaryFixture.calendar)
        let first = try #require(session.orderedSteps.first)
        let second = try #require(session.orderedSteps.last)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: first, at: Self.noon + 60)
        try journal.keepRunThrough(Self.whole(.clean), ofRunAt: Self.noon + 60, in: first)
        try journal.recordRep(
            clean: false, coldRun: false, tempo: .song(atBPM: 90), in: second,
            at: Self.noon + 120)
        store.refusing {
            try journal.keepRunThrough(Self.whole(.stopped), ofRunAt: Self.noon + 120, in: second)
        }

        // Act
        try Self.end(session, in: journal)

        // Assert
        #expect(
            try journal.reviewFacts(of: sam)[songB]
                == ReviewFacts(lastWholeReviewAt: Self.noon + 60, stoppedInARow: 0))
    }
}
