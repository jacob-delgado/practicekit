import Foundation
@_spi(DerivedFactsTesting) @_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// The song "Song A" names in these tests: each session's own.
private let songA = SongID()
/// The song "Song B" names in these tests, reviewed.
private let songB = SongID()
/// The song "Song C" names in these tests, reviewed.
private let songC = SongID()

/// What is derived of a person's practice, read only once built with
/// this build's folds: a person whose rows were built with others waits
/// for the rebuild, which writes them afresh slice by slice, each write a
/// function of the rows at its turn, and starts again when cut short.
@MainActor
struct DerivedFactsRebuildTests {
    private static var noon: Date { DaySummaryFixture.noon }
    private static let hour: TimeInterval = 3_600
    private static let day: TimeInterval = 86_400

    /// Every day these tests' histories could name.
    private static var everyDay: ClosedRange<DayNumber> {
        let calendar = DaySummaryFixture.calendar
        return DayNumber(noon - 400 * day, in: calendar)...DayNumber(noon + 400 * day, in: calendar)
    }

    /// A read of what is derived of a person's practice.
    enum DerivedRead: CaseIterable, Sendable {
        case daySummaries, reviewFacts, quizStandings, quizRecall

        /// Reads it of `person` in `journal`.
        @MainActor
        func read(of person: Person, in journal: Journal) throws {
            switch self {
            case .daySummaries: _ = try journal.daySummaries(of: person, days: everyDay)
            case .reviewFacts: _ = try journal.reviewFacts(of: person)
            case .quizStandings: _ = try journal.quizStandings(of: person, days: everyDay)
            case .quizRecall: _ = try journal.quizRecall(of: person)
            }
        }
    }

    @Test(arguments: DerivedRead.allCases)
    func aStalePersonsReadWaitsBeforeTheRebuildStarts(_ read: DerivedRead) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(on: songA, for: sam, at: Self.noon, in: journal)

        // Act
        try journal.forgetDerivedFactsFingerprint(of: sam)

        // Assert
        #expect(!journal.derivedFactsAreCurrent(for: sam))
        #expect(throws: Journal.Failure.derivedFactsUpdating) {
            try read.read(of: sam, in: journal)
        }
    }

    @Test(arguments: DerivedRead.allCases)
    func aNewPersonsReadReads(_ read: DerivedRead) throws {
        // Arrange
        let journal = try Journal.inMemory()

        // Act
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Assert
        #expect(journal.derivedFactsAreCurrent(for: sam))
        #expect(throws: Never.self) { try read.read(of: sam, in: journal) }
    }

    @Test
    func aTravelersDaysRebuiltTwoSessionsASliceAreAFreshFold() async throws {
        // Arrange: two sessions on each of March 1 and 2 where they
        // began, in Tokyo and in Los Angeles, their summaries deleted
        var kept = DaySummaries()
        let stale = try await StaleJournal(knowing: [songA]) { journal, sam in
            for (zone, hoursIn) in [
                ("Asia/Tokyo", 1.0), ("Asia/Tokyo", 15.5),
                ("America/Los_Angeles", 30.0), ("America/Los_Angeles", 41.0),
            ] {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = try #require(TimeZone(identifier: zone))
                try Self.session(
                    on: songA, for: sam, at: Self.marchFirst + hoursIn * Self.hour, in: journal,
                    calendar: calendar)
            }
            kept = try journal.daySummaries(of: sam, days: Self.everyDay)
        } breaking: { other in
            for row in try other.fetch(FetchDescriptor<SongDaySummary>()) { other.delete(row) }
        }

        // Act
        try await stale.journal.rebuildDerivedFacts(for: stale.sam, sessionsASlice: 2)

        // Assert
        #expect(kept.songs.count == 2)
        #expect(try stale.journal.daySummaries(of: stale.sam, days: Self.everyDay) == kept)
    }

    @Test
    func aStatusChangeMidRebuildLeavesReviewsAsTheirRunsFold() async throws {
        // Arrange: Song B and Song C reviewed on three days, B's stopping,
        // each song's review facts broken
        let stale = try await StaleJournal(knowing: [songA, songB, songC]) { journal, sam in
            for song in [songB, songC] {
                try journal.setStatus(.ableToPlay, of: song, for: sam, at: Self.noon - Self.day)
            }
            for day in 0..<3 {
                let start = Self.noon + Double(day) * Self.day
                try Self.reviews(
                    [(songB, .stopped), (songC, .clean)], for: sam, at: start, in: journal)
            }
        } breaking: { other in
            for row in try other.fetch(FetchDescriptor<SongProgress>()) {
                row.setValue(forKey: \.wholeReviewsStoppedInARow, to: 7)
            }
        }
        var turns = 0

        // Act: Song B out of Can play and back at every turn
        try await stale.journal.rebuildDerivedFacts(
            for: stale.sam, sessionsASlice: 1,
            between: {
                turns += 1
                try stale.journal.setStatus(
                    turns.isMultiple(of: 2) ? .ableToPlay : .workingOn, of: songB, for: stale.sam,
                    at: Self.noon - Self.day + Double(turns) * 60)
            })

        // Assert
        #expect(turns > 3)
        #expect(stale.journal.derivedFactsAreCurrent(for: stale.sam))
        #expect(try stale.journal.walkingInvariantViolations() == [])
    }

    /// A write between two slices that counts a song's reviews afresh
    /// keeps them all, newer than the slices still to come: those slices
    /// count afresh too, never on from it, or each stopped review would
    /// count again.
    @Test
    func reviewsCountedAfreshBetweenSlicesAreCountedOnce() async throws {
        // Arrange: Song B reviewed on three days, each review stopped,
        // its review facts broken
        let stale = try await StaleJournal(knowing: [songA, songB]) { journal, sam in
            try journal.setStatus(.ableToPlay, of: songB, for: sam, at: Self.noon - Self.day)
            for day in 0..<3 {
                try Self.reviews(
                    [(songB, .stopped)], for: sam, at: Self.noon + Double(day) * Self.day,
                    in: journal)
            }
        } breaking: { other in
            for row in try other.fetch(FetchDescriptor<SongProgress>()) {
                row.setValue(forKey: \.wholeReviewsStoppedInARow, to: 7)
            }
        }
        var turns = 0

        // Act: after the first day's slice, Song B out of Can play and
        // back since before its reviews, which counts all three afresh
        try await stale.journal.rebuildDerivedFacts(
            for: stale.sam, sessionsASlice: 1,
            between: {
                turns += 1
                guard turns == 2 else { return }
                for (status, minutes) in [(SongProgress.Status.workingOn, 1.0), (.ableToPlay, 2)] {
                    try stale.journal.setStatus(
                        status, of: songB, for: stale.sam, at: Self.noon - Self.day + minutes * 60)
                }
            })

        // Assert
        #expect(turns > 3)
        #expect(try stale.journal.reviewFacts(of: stale.sam)[songB]?.stoppedInARow == 3)
        #expect(try stale.journal.walkingInvariantViolations() == [])
    }

    @Test
    func aRebuildCutShortStartsAgainAndEnds() async throws {
        // Arrange: sessions on three days, their summaries deleted
        var kept = DaySummaries()
        let stale = try await StaleJournal(knowing: [songA]) { journal, sam in
            for day in 0..<3 {
                try Self.session(
                    on: songA, for: sam, at: Self.noon + Double(day) * Self.day, in: journal)
            }
            kept = try journal.daySummaries(of: sam, days: Self.everyDay)
        } breaking: { other in
            for row in try other.fetch(FetchDescriptor<SongDaySummary>()) { other.delete(row) }
        }
        var turns = 0

        // Act: cut short at its first turn, before any write, then again
        await #expect(throws: CancellationError.self) {
            try await stale.journal.rebuildDerivedFacts(
                for: stale.sam, sessionsASlice: 1,
                between: {
                    turns += 1
                    throw CancellationError()
                })
        }
        let cutShort = stale.journal.derivedFactsAreCurrent(for: stale.sam)
        try await stale.journal.rebuildDerivedFacts(for: stale.sam, sessionsASlice: 1)

        // Assert
        #expect(turns == 1)
        #expect(!cutShort)
        #expect(try stale.journal.daySummaries(of: stale.sam, days: Self.everyDay) == kept)
    }

    @Test
    func removingThePersonCancelsOnlyTheirRebuild() async throws {
        // Arrange: Sam's and Alex's sessions on three days, both stale
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for (person, day) in [sam, alex].flatMap({ person in (0..<3).map { (person, $0) } }) {
            try Self.session(
                on: songA, for: person, at: Self.noon + Double(day) * Self.day, in: journal)
        }
        try journal.forgetDerivedFactsFingerprint(of: sam)
        try journal.forgetDerivedFactsFingerprint(of: alex)

        // Act
        await #expect(throws: CancellationError.self) {
            try await journal.rebuildDerivedFacts(
                for: sam, sessionsASlice: 1, between: { try journal.beginRemoving(sam) })
        }
        try await journal.rebuildDerivedFacts(for: alex, sessionsASlice: 1)

        // Assert
        #expect(journal.derivedFactsAreCurrent(for: alex))
    }

    /// A standing kept with a best rank this build doesn't name, as a
    /// build naming more ranks may have kept, is written afresh by the
    /// rebuild, even where the fold finds the first rank, which an
    /// unnamed one reads as.
    @Test func aStandingsUnnamedBestRankIsWrittenAfresh() async throws {
        // Arrange: every standing's best rank one this build doesn't name
        let stale = try await StaleJournal(knowing: []) { journal, sam in
            try await GoldenWriter.writeAll(for: sam, in: journal)
        } breaking: { other in
            for row in try other.fetch(FetchDescriptor<QuizDayStanding>()) {
                row.setValue(forKey: \.best, to: 99)
            }
        }
        let firstRank = GoldenWriter.quizStandings.values.flatMap(\.standings.values)
            .filter { $0.best == .beginner }
        try #require(!firstRank.isEmpty, "a standing the fold leaves at the first rank")

        // Act
        try await stale.journal.rebuildDerivedFacts(for: stale.sam)

        // Assert
        let bests = try stale.saved {
            try $0.fetch(FetchDescriptor<QuizDayStanding>()).map(\.best)
        }
        #expect(!bests.isEmpty)
        #expect(bests.allSatisfy { QuizRank(rawValue: $0) != nil })
    }

    /// A session's days a write; three sessions' days, so every slice
    /// past the first spans days with reviews on any Mac; or the app's
    /// own slices, sized by how long the write before took: from two
    /// sessions' days on, each counting the reviews of every session in
    /// it on from the slices before.
    @Test(arguments: [1, 3, nil] as [Int?])
    func theGoldenHistoryRebuiltFromNothingIsItsFold(sessionsASlice: Int?) async throws {
        // Arrange: every row derived of the golden history deleted, and
        // each song's review facts and each quiz day's counts broken
        let stale = try await StaleJournal(knowing: []) { journal, sam in
            try await GoldenWriter.writeAll(for: sam, in: journal)
        } breaking: { other in
            for row in try other.fetch(FetchDescriptor<SongDaySummary>()) { other.delete(row) }
            for row in try other.fetch(FetchDescriptor<SectionDaySummary>()) { other.delete(row) }
            for row in try other.fetch(FetchDescriptor<QuizDayStanding>()) { other.delete(row) }
            for row in try other.fetch(FetchDescriptor<QuizQuestionSummary>()) { other.delete(row) }
            for row in try other.fetch(FetchDescriptor<SongProgress>()) {
                row.setValue(forKey: \.wholeReviewsStoppedInARow, to: 7)
                row.setValue(forKey: \.lastWholeReviewAt, to: Date(timeIntervalSince1970: 0))
            }
            for row in try other.fetch(FetchDescriptor<QuizDay>()) {
                row.setValue(forKey: \.namedAnswerCount, to: 9)
                row.setValue(forKey: \.rightAnswerCount, to: 9)
            }
        }
        var reported: [DerivedFacts.Progress] = []

        // Act
        try await stale.journal.rebuildDerivedFacts(
            for: stale.sam, sessionsASlice: sessionsASlice, progress: { reported.append($0) })

        // Assert
        let (journal, sam, days) = (stale.journal, stale.sam, GoldenWriter.everyDay)
        #expect(try journal.daySummaries(of: sam, days: days) == GoldenWriter.daySummaries)
        #expect(try journal.reviewFacts(of: sam) == GoldenWriter.reviewFacts)
        #expect(try journal.quizStandings(of: sam, days: days) == GoldenWriter.quizStandings)
        #expect(try journal.quizRecall(of: sam).latest == GoldenWriter.latestAnswers)
        #expect(reported.map(\.done) == reported.map(\.done).sorted())
        #expect(reported.last?.fraction == 1)
    }

    /// March 1, 2027, midnight UTC.
    private static let marchFirst = Date(timeIntervalSince1970: 1_803_859_200)

    /// `person`'s session on `song` at `start`, its step held at 80 BPM
    /// for five clean reps, ended ten minutes after it began.
    private static func session(
        on song: SongID, for person: Person, at start: Date, in journal: Journal,
        calendar: Calendar = DaySummaryFixture.calendar
    ) throws {
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        for rep in 1...5 {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 80), in: step,
                at: start + Double(rep))
        }
        try DaySummaryFixture.end(session, in: journal)
    }

    /// `person`'s session on Song A at `start` reviewing each song whole,
    /// its run ending as said, ended ten minutes after it began.
    private static func reviews(
        _ reviews: [(SongID, ReviewRun.Ending)], for person: Person, at start: Date,
        in journal: Journal
    ) throws {
        let session = try journal.startSession(
            for: person, song: songA,
            steps: reviews.map { SessionStep.Plan(step: .review, minutes: 5, item: .song($0.0)) },
            at: start, calendar: DaySummaryFixture.calendar)
        for (index, (step, review)) in zip(session.orderedSteps, reviews).enumerated() {
            let played = start + Double(index + 1) * 60
            try journal.recordRep(
                clean: review.1 == .clean, coldRun: false, tempo: .song(atBPM: 90), in: step,
                at: played)
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: review.1), ofRunAt: played, in: step)
        }
        try DaySummaryFixture.end(session, in: journal)
    }
}

/// A journal in a folder of its own whose history for Sam was written,
/// then their derived rows broken from another context and the folds
/// they were built with forgotten, as an earlier build's would be: opened
/// afresh.
@MainActor
struct StaleJournal {
    let journal: Journal
    let sam: Person
    private let folder: TemporaryFolder

    /// What `read` reads of the store as saved, in a context of its own.
    func saved<Value>(_ read: (ModelContext) throws -> Value) throws -> Value {
        try read(
            ModelContext(
                try ModelContainer(
                    for: Journal.schema,
                    configurations: ModelConfiguration(url: folder.file("journal.store")))))
    }

    /// `history` written of Sam in a journal knowing `songs`, then
    /// `breaking` done in another context.
    init(
        knowing songs: [SongID], writing history: @MainActor (Journal, Person) async throws -> Void,
        breaking: (ModelContext) throws -> Void
    ) async throws {
        folder = try TemporaryFolder()
        do {
            let writer = try Journal(storage: .folder(folder.journal))
            for song in songs { try writer.know(song) }
            let sam = try writer.addPerson(named: "Sam", role: .student)
            try await history(writer, sam)
            try writer.forgetDerivedFactsFingerprint(of: sam)
        }
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        try breaking(other)
        try other.save()
        journal = try Journal(storage: .folder(folder.journal))
        sam = try #require(try journal.people().first)
    }
}
