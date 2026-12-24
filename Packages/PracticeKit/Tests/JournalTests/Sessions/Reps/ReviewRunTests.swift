import Foundation
@_spi(JournalInvariants) import Journal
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
/// The song "Song E" names in these tests.
private let songE = SongID()

/// A review plays its song once through: its first run is kept as it is
/// rated, Clean or Miss, and again as a miss says whether it kept going
/// or stopped, and where it slipped. A play-through is kept as one, and a
/// run over one part keeps the part.
@MainActor
struct ReviewRunTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    /// Song B's verse and bridge, as the journal keeps them.
    private static let sections = [
        SongSection(name: "Verse", start: 0, end: 30),
        SongSection(name: "Bridge", start: 60, end: 75),
    ]
    private static let verse = ReviewRun.Part(id: sections[0].id, name: "Verse")
    private static let bridge = ReviewRun.Part(id: sections[1].id, name: "Bridge")

    /// A journal that knows the five songs, Song B with its verse and
    /// bridge.
    private static func journal() throws -> Journal {
        let journal = try Journal.inMemory(knowing: songA, songB, songC, songD, songE)
        try journal.setSections(SongSections(sections), of: songB)
        return journal
    }

    /// `person`'s session at `date` reviewing the song `item`: the review
    /// step.
    private static func review(
        _ item: PracticeItem, by person: Person, in journal: Journal, at date: Date = noon
    ) throws -> SessionStep {
        let session = try journal.startSession(
            for: person, song: songA,
            steps: [SessionStep.Plan(step: .review, minutes: 10, item: item)],
            at: date)
        return try #require(session.orderedSteps.first)
    }

    /// The run through `step`'s song, clean or not, played a minute in at
    /// `tempoBPM`, and kept as `rating` says.
    private static func runThrough(
        clean: Bool, _ rating: ReviewRun.Rating, tempoBPM: Int = 92,
        guitar: GuitarPart = .heard, in step: SessionStep, of journal: Journal
    ) throws {
        let start = step.session.startedAt
        try journal.recordRep(
            clean: clean, coldRun: false, tempo: .song(atBPM: tempoBPM), guitar: guitar, in: step,
            at: start + 60)
        try journal.keepRunThrough(rating, ofRunAt: start + 60, in: step)
    }

    @Test func aMissIsKeptAsSoonAsItIsMarked() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)

        // Act: nothing answered yet, as when the person moves on
        try Self.runThrough(
            clean: false, ReviewRun.Rating(kind: .review, ending: .missed), in: step, of: journal)

        // Assert: a miss, never read as kept going
        #expect(
            try journal.tally(of: step).runThrough?.rating
                == ReviewRun.Rating(kind: .review, ending: .missed))
        #expect(
            try journal.reviews(ofSong: songB, for: sam, since: nil, before: .distantFuture)
                .latest
                == ReviewRun(
                    item: PracticeItem.song(songB).key, playedAt: Self.noon + 60,
                    rating: ReviewRun.Rating(kind: .review, ending: .missed)))
    }

    @Test func answeringTheQuestionsKeepsThemWithTheSameRun() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        var rating = ReviewRun.Rating(kind: .review, ending: .missed)
        try Self.runThrough(clean: false, rating, in: step, of: journal)

        // Act
        rating.ending = .stopped
        try journal.keepRunThrough(rating, ofRunAt: Self.noon + 60, in: step)
        rating.slippedIn = Self.bridge
        try journal.keepRunThrough(rating, ofRunAt: Self.noon + 60, in: step)

        // Assert: one run, as last answered
        let kept = try journal.tally(of: step).runThrough?.rating
        #expect(kept?.ending == .stopped)
        #expect(kept?.slippedIn == Self.bridge)
        #expect(try journal.rowCounts()["RunThroughRecord"] == 1)
    }

    @Test func aPlayThroughOfOnePartIsKeptAsPlayed() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)

        // Act
        try Self.runThrough(
            clean: true, ReviewRun.Rating(kind: .playThrough, part: Self.verse, ending: .clean),
            in: step, of: journal)

        // Assert
        let rating = try journal.tally(of: step).runThrough?.rating
        #expect(rating?.kind == .playThrough)
        #expect(rating?.part == Self.verse)
    }

    @Test func aSlipInAPartRemovedSinceIsKeptWithoutItsPart() throws {
        // Arrange: a miss; then the bridge, which nothing names yet, is
        // removed in another window
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        try Self.runThrough(
            clean: false, ReviewRun.Rating(kind: .review, ending: .missed), in: step, of: journal)
        try journal.setSections(SongSections([Self.sections[0]]), of: songB)

        // Act
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: .keptGoing, slippedIn: Self.bridge),
            ofRunAt: Self.noon + 60, in: step)

        // Assert: how it went is kept; where it slipped is gone with the
        // part
        let rating = try journal.tally(of: step).runThrough?.rating
        #expect(rating?.ending == .keptGoing)
        #expect(rating != nil && rating?.slippedIn == nil)
    }

    @Test func aRunThroughOfAPartRemovedBeforeItWasKeptIsLeftOutItsRunKept() throws {
        // Arrange: the verse is removed in another window as its run is
        // played, so nothing named it
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        try journal.setSections(SongSections([Self.sections[1]]), of: songB)

        // Act
        try Self.runThrough(
            clean: true, ReviewRun.Rating(kind: .review, part: Self.verse, ending: .clean),
            in: step, of: journal)

        // Assert: never kept as a run through the whole song; the run is
        // still counted
        let tally = try journal.tally(of: step)
        #expect(tally.runThrough == nil)
        #expect(tally.line == "1 clean at 92 BPM, 0 misses")
    }

    @Test func aRunThroughsPartOfAnotherSongIsRefused() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songC), by: sam, in: journal)
        try journal.recordRep(
            clean: false, coldRun: false, tempo: .song(atBPM: 92), in: step, at: Self.noon + 60)

        // Act & Assert: Song B's bridge is no part of Song C
        #expect(throws: Journal.Failure.sectionUnknown) {
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .stopped, slippedIn: Self.bridge),
                ofRunAt: Self.noon + 60, in: step)
        }
    }

    @Test func aReviewFromBeforeRunThroughsWereKeptHasNone() throws {
        // Arrange: a review of the time counted clean reps in a row
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        for offset in 1...3 {
            try journal.recordRep(
                clean: offset > 1, coldRun: false, tempo: .song(atBPM: 80), in: step,
                at: Self.noon + Double(offset) * 60)
        }

        // Act
        let tally = try journal.tally(of: step)

        // Assert: its reps are counted as they were
        #expect(tally.runThrough == nil)
        #expect(tally.line == "2 clean at 80 BPM, 1 miss")
    }

    @Test func aReviewsTallyLeadsWithItsRunThroughThenCountsTheRepsAfter() throws {
        // Arrange: at full speed with the song's guitar off, a miss that
        // kept going, slipped in the bridge; then two clean reps of it,
        // slower
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        try Self.runThrough(
            clean: false,
            ReviewRun.Rating(kind: .review, ending: .keptGoing, slippedIn: Self.bridge),
            tempoBPM: 100, guitar: .silent, in: step, of: journal)
        for offset in 2...3 {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 82), in: step,
                at: Self.noon + Double(offset) * 60)
        }

        // Act
        let tally = try journal.tally(of: step)

        // Assert
        #expect(
            tally.line
                == "once through at full speed (100 BPM), the song's guitar off: miss, kept going, "
                + "slipped in the Bridge; 2 clean at 82 BPM, 0 misses")
    }

    @Test func theRunOnceMoreAfterTheLoopIsSaidApart() throws {
        // Arrange: a miss, the bridge looped to 3 clean, then the song
        // once more
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        try Self.runThrough(
            clean: false,
            ReviewRun.Rating(kind: .review, ending: .keptGoing, slippedIn: Self.bridge),
            tempoBPM: 100, guitar: .silent, in: step, of: journal)
        for offset in 2...4 {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 83), in: step,
                at: Self.noon + Double(offset) * 60)
        }
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 100), guitar: .silent, in: step,
            at: Self.noon + 300)

        // Act
        try journal.keepOnceMore(in: step)

        // Assert
        #expect(
            try journal.tally(of: step).line
                == "once through at full speed (100 BPM), the song's guitar off: miss, kept going, "
                + "slipped in the Bridge; 3 clean at 83 BPM, 0 misses; then once more: clean at "
                + "100 BPM")
    }

    @Test func aSongsLatestRunIsThePersonsOwnPlayed() throws {
        // Arrange: Sam's reviews of Song B the next day, then today, Ana's
        // later the next day, and Sam's review of Song B not played yet
        let journal = try Journal.inMemory(knowing: songA, songB, songC, songD, songE)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let clean = ReviewRun.Rating(kind: .review, ending: .clean)
        try Self.runThrough(
            clean: true, clean,
            in: try Self.review(
                .song(songB), by: sam, in: journal, at: Self.noon + 86_400),
            of: journal)
        try Self.runThrough(
            clean: true, clean, in: try Self.review(.song(songB), by: sam, in: journal),
            of: journal)
        try Self.runThrough(
            clean: true, clean,
            in: try Self.review(.song(songB), by: ana, in: journal, at: Self.noon + 90_000),
            of: journal)
        _ = try Self.review(.song(songB), by: sam, in: journal, at: Self.noon + 2 * 86_400)

        // Act
        let reviews = try journal.reviews(
            ofSong: songB, for: sam, since: nil, before: .distantFuture)

        // Assert: not Ana's, and a review never played has no run
        #expect(reviews.latest?.playedAt == Self.noon + 86_400 + 60)
    }

    @Test func removingAPersonRemovesTheirRunThroughs() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC, songD, songE)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let stopped = ReviewRun.Rating(kind: .review, ending: .stopped)
        try Self.runThrough(
            clean: false, stopped, in: try Self.review(.song(songB), by: ana, in: journal),
            of: journal)
        try Self.runThrough(
            clean: false, stopped, in: try Self.review(.song(songB), by: sam, in: journal),
            of: journal)

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Ana's alone is left
        #expect(
            try journal.rowCounts()["RunThroughRecord"] == 1)
        #expect(
            try journal.reviews(ofSong: songB, for: ana, since: nil, before: .distantFuture)
                .latest?.ending == .stopped)
    }

    @Test func aRatingWaitsForItsRunToBeSaved() throws {
        // Arrange: the run through's save was refused, then a run after
        // it was saved
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        store.refusing {
            try journal.recordRep(
                clean: false, coldRun: false, tempo: .song(atBPM: 92), guitar: .heard, in: step,
                at: Self.noon + 60)
        }
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 84), guitar: .heard, in: step,
            at: Self.noon + 300)

        // Act & Assert: said, to be tried again once the run through is
        // saved, and not kept with the later run, the one run kept
        #expect(throws: ReviewRun.Failure.runNotSaved) {
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .stopped), ofRunAt: Self.noon + 60,
                in: step)
        }
        #expect(try journal.rowCounts()["RepRecord"] == 1)
    }
}

extension ReviewRunTests {
    /// A rating whose write was rolled back is kept when tried again: the
    /// one rolled back is no rating of its run's.
    @Test func aRatingTriedAgainAfterItsWriteWasRolledBackIsKept() throws {
        // Arrange: the run through saved, its rating's save refused
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        try journal.recordRep(
            clean: false, coldRun: false, tempo: .song(atBPM: 92), guitar: .heard, in: step,
            at: Self.noon + 60)
        let stopped = ReviewRun.Rating(kind: .review, ending: .stopped)
        store.refusing { try journal.keepRunThrough(stopped, ofRunAt: Self.noon + 60, in: step) }

        // Act: Try Again
        try journal.keepRunThrough(stopped, ofRunAt: Self.noon + 60, in: step)

        // Assert
        #expect(try journal.rowCounts()["RunThroughRecord"] == 1)
        #expect(try journal.tally(of: step).runThrough?.rating == stopped)
    }

    /// A rating whose write was rolled back, and never tried again, is no
    /// run through of its step's.
    @Test func aRatingRolledBackIsNoRunThroughOfItsStep() throws {
        // Arrange: the run played
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 92), guitar: .heard, in: step,
            at: Self.noon + 60)

        // Act: its rating's save refused
        store.refusing {
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: Self.noon + 60, in: step)
        }

        // Assert
        #expect(try journal.tally(of: step).runThrough == nil)
    }

    /// A rating whose write was rolled back, and never tried again, is
    /// kept by no session's end. It held on macOS 27.0.1 before the
    /// rollback fetched the rep, as the end reads its step's reps afresh:
    /// a guard of what is stored.
    @Test func aRatingRolledBackIsKeptByNoSessionEnd() throws {
        // Arrange: the run played, its rating's save refused
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review(.song(songB), by: sam, in: journal)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 92), guitar: .heard, in: step,
            at: Self.noon + 60)
        store.refusing {
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: Self.noon + 60, in: step)
        }

        // Act
        try journal.end(
            step.session, as: .finished, at: Self.noon + 120,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: []))

        // Assert: ended, with no run through, and none stored
        #expect(step.session.state == .ended(.finished, at: Self.noon + 120))
        #expect(try journal.tally(of: step).runThrough == nil)
        #expect(try journal.rowCounts()["RunThroughRecord"] == 0)
    }
}
