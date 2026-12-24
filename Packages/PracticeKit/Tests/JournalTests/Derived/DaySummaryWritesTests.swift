import Foundation
@_spi(DerivedFactsTesting) @_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// Every write into an ended session folds its day afresh in the same
/// save, all of it or none: a loop saved as a section, a write tried
/// again after the end, a failed save and a removal. A Debug build fails
/// a write that changed a day's sessions and left its summaries as they
/// were.
@MainActor
struct DaySummaryWritesTests {
    private static var day: DayNumber { DaySummaryFixture.day }
    private static var noon: Date { DaySummaryFixture.noon }
    private static let riff = RepLoop(seconds: 62...68, leeway: 2)

    /// Whether SwiftData here leaves a write's rolled-back inserts in
    /// their parents' links: on macOS 27.0.x and the iOS simulator (the
    /// Journal guide, *Writes and reads*).
    private static var keepsRolledBackInserts: Bool {
        #if os(macOS)
            let version = ProcessInfo.processInfo.operatingSystemVersion
            return version.majorVersion == 27 && version.minorVersion == 0
        #else
            return true
        #endif
    }

    private static func journal(on store: RefusingStore) throws -> Journal {
        let journal = try store.journal()
        try journal.know(songA)
        return journal
    }

    @Test func aLoopSavedAsASectionAfterItsSessionEndedSummarizesTheSection() throws {
        // Arrange: five clean at 90 over a plain loop, the session ended
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
        var played = DaySummaryFixture.Reps(
            step: try #require(session.orderedSteps.first), journal: journal)
        try played.reps(atBPM: [90, 90, 90, 90, 90], covering: .loop, over: Self.riff)
        try DaySummaryFixture.end(session, in: journal)

        // Act: the loop saved as Riff
        let riff = try journal.section(
            SongSection(name: "Riff", start: 62, end: 68), of: songA)
        try journal.markLoopRuns(over: 62...68, ofSong: songA, for: sam, asSection: riff)

        // Assert
        let summaries = try journal.daySummaries(of: sam, days: Self.day...Self.day)
        #expect(
            summaries.sections == [
                SectionDayKey(song: songA, section: riff, day: Self.day): SectionDayFacts(
                    heldSpeed: 0.9, fastestSpeed: 0.9, bestSpeed: 0.9)
            ])
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aRepTriedAgainAfterItsSessionEndedIsSummarized() throws {
        // Arrange: a clean rep at 80 kept; one at 95 refused once, and
        // the session ended
        let store = RefusingStore()
        let journal = try Self.journal(on: store)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 80), in: step, at: Self.noon + 1)
        store.refusing {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 95), in: step,
                at: Self.noon + 2)
        }
        try DaySummaryFixture.end(session, in: journal)

        // Act: Try Again
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 95), in: step, at: Self.noon + 2)

        // Assert
        let summaries = try journal.daySummaries(of: sam, days: Self.day...Self.day)
        let songDay = try #require(summaries.songs[SongDayKey(song: songA, day: Self.day)])
        #expect(songDay.fastestSpeed == 0.95)
        #expect(songDay.lastSpeed == 0.95)
        let repsStored = try journal.rowCounts()["RepRecord"]
        withKnownIssue("The session's end keeps the rep rolled back (#547)") {
            #expect(repsStored == 2)
        } when: {
            Self.keepsRolledBackInserts
        }
        #expect(try journal.invariantViolations() == [])
    }

    /// A step whose only rep was refused is no practice of its song's
    /// once its session ends: the end keeps no rep, and the day's
    /// summary agrees with a fold of what is kept.
    @Test func aSongWhoseOnlyRepWasRefusedIsNoPracticeOnceItsSessionEnds() throws {
        // Arrange: the step's one rep refused
        let store = RefusingStore()
        let journal = try Self.journal(on: store)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
        let step = try #require(session.orderedSteps.first)
        store.refusing {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 95), in: step,
                at: Self.noon + 2)
        }

        // Act
        try DaySummaryFixture.end(session, in: journal)

        // Assert
        #expect(session.state == .ended(.finished, at: Self.noon + 600))
        #expect(try journal.rowCounts()["RepRecord"] == 0)
        #expect(try journal.daySummaries(of: sam, days: Self.day...Self.day).songs == [:])
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aSummaryFoldedInAWriteThatFailsToSaveStaysAsItWas() throws {
        // Arrange: a morning held at 80; an afternoon held at 90 over the
        // song and its verse, whose end the store refuses
        let store = RefusingStore()
        let journal = try Self.journal(on: store)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let verse = try journal.section("Verse", of: songA)
        let morning = try DaySummaryFixture.start(
            songA, for: sam, in: journal, at: Self.noon - 7_200)
        var played = DaySummaryFixture.Reps(
            step: try #require(morning.orderedSteps.first), journal: journal)
        try played.reps(atBPM: [80, 80, 80, 80, 80])
        try DaySummaryFixture.end(morning, in: journal)
        let afternoon = try DaySummaryFixture.start(songA, for: sam, in: journal)
        played = DaySummaryFixture.Reps(
            step: try #require(afternoon.orderedSteps.first), journal: journal)
        try played.reps(atBPM: [90, 90, 90, 90, 90])
        try played.reps(
            atBPM: [90, 90, 90, 90, 90], covering: .section(id: verse, name: "Verse"))

        // Act
        store.refusing {
            try DaySummaryFixture.end(afternoon, in: journal)
        }

        // Assert: the morning's alone, the verse's day never kept
        let summaries = try journal.daySummaries(of: sam, days: Self.day...Self.day)
        #expect(summaries.songs[SongDayKey(song: songA, day: Self.day)]?.heldSpeed == 0.8)
        #expect(summaries.sections == [:])
        #expect(try journal.invariantViolations() == [])
    }

    /// Song A's ended session whose one step reviewed Song B, its run
    /// played a minute in: the review step.
    private static func endedReviewOfSongB(
        in journal: Journal
    ) throws -> (session: PracticeSession, review: SessionStep) {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [SessionStep.Plan(step: .review, minutes: 10, item: .song(songB))],
            at: noon, calendar: DaySummaryFixture.calendar)
        let review = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: review, at: noon + 60)
        return (session, review)
    }

    @Test func aRunThroughRatedAfterItsSessionEndedIsSummarized() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let (session, review) = try Self.endedReviewOfSongB(in: journal)
        try DaySummaryFixture.end(session, in: journal)

        // Act
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: Self.noon + 60, in: review)

        // Assert
        let summaries = try journal.daySummaries(of: session.person, days: Self.day...Self.day)
        #expect(
            summaries.songs == [
                SongDayKey(song: songB, day: Self.day): SongDayFacts(ranThrough: true)
            ])
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aStepLeftOnNoSongAfterItsSessionEndedLosesItsRunThroughsDay() throws {
        // Arrange: Song B's run through kept, and the session ended
        let journal = try Journal.inMemory(knowing: songA, songB)
        let (session, review) = try Self.endedReviewOfSongB(in: journal)
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: Self.noon + 60, in: review)
        try DaySummaryFixture.end(session, in: journal)

        // Act: the step changed after all, which leaves a step with runs
        // on no one item
        try journal.change(stepAt: 0, of: session, to: .song(songA))

        // Assert
        #expect(
            try journal.daySummaries(of: session.person, days: Self.day...Self.day)
                == DaySummaries())
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aPersonsSummariesGoWithThem() async throws {
        // Arrange: Sam and Alex each played Song A and its verse
        let journal = try Journal.inMemory(knowing: songA)
        let verse = try journal.section("Verse", of: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            let session = try DaySummaryFixture.start(songA, for: person, in: journal)
            var played = DaySummaryFixture.Reps(
                step: try #require(session.orderedSteps.first), journal: journal)
            try played.reps(atBPM: [90], covering: .section(id: verse, name: "Verse"))
            try DaySummaryFixture.end(session, in: journal)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex's alone remain
        #expect(try journal.rowCounts()["SongDaySummary"] == 1)
        #expect(try journal.rowCounts()["SectionDaySummary"] == 1)
        #expect(try journal.daySummaries(of: alex, days: Self.day...Self.day).songs.count == 1)
        #expect(try journal.invariantViolations() == [])
    }

    /// An input of an ended day deleted: a rep, or the whole session.
    enum Deleted: CaseIterable {
        case rep, session
    }

    @Test(arguments: Deleted.allCases)
    func aWriteThatDeletesAnInputOfADayAndKeepsItsSummariesFails(_ deleted: Deleted) throws {
        // Arrange: Sam's ended session of five clean at 80, then one at 90
        let journal = try Journal.uncheckedInMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
        let step = try #require(session.orderedSteps.first)
        var played = DaySummaryFixture.Reps(step: step, journal: journal)
        try played.reps(atBPM: [80, 80, 80, 80, 80, 90])
        try DaySummaryFixture.end(session, in: journal)
        let fastest = try #require(step.orderedReps.last)

        // Act & Assert: deleted, its day folded from it as before
        #expect(
            throws: Journal.Failure.derivedFactsNotKept(
                "the day summaries of person \(sam.id) on day \(Self.day.rawValue)")
        ) {
            switch deleted {
            case .rep: try journal.deleteForgettingTheRecompute(fastest)
            case .session: try journal.deleteForgettingTheRecompute(session)
            }
        }
    }

    @Test func aWriteIntoADayWhoseSummariesWereLeftBehindFails() throws {
        // Arrange: Sam's ended session of six clean at 80, one of them
        // made a cold run from another context, which no journal write
        // would do, so the day's summaries no longer fold from it
        let folder = try TemporaryFolder()
        let samID: UUID
        do {
            let journal = try Journal(storage: .folder(folder.journal))
            try journal.know(songA)
            let sam = try journal.addPerson(named: "Sam", role: .student)
            samID = sam.id
            let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
            var played = DaySummaryFixture.Reps(
                step: try #require(session.orderedSteps.first), journal: journal)
            try played.reps(atBPM: [80, 80, 80, 80, 80, 80])
            try DaySummaryFixture.end(session, in: journal)
        }
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let rep = try #require(try other.fetch(FetchDescriptor<RepRecord>()).first)
        rep.setValue(forKey: \.isColdRun, to: true)
        try other.save()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try #require(try journal.people().first)
        let session = try #require(
            try journal.sessions(for: sam, in: DaySummaryFixture.dayInterval).first)

        // Act & Assert: rating the session, which folds nothing
        #expect(
            throws: Journal.Failure.derivedFactsNotKept(
                "the day summaries of person \(samID) on day \(Self.day.rawValue)")
        ) {
            try journal.rate(session, feeling: .aboutRight, note: "")
        }
    }
}

extension DaySummaryWritesTests {
    /// Sam's session on Song A whose second step reviews Song B, with no
    /// reps yet.
    private static func songAThenAReviewOfSongB(in journal: Journal) throws -> PracticeSession {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        return try journal.startSession(
            for: sam, song: songA,
            steps: [
                SessionStep.Plan(step: .song, minutes: 5),
                SessionStep.Plan(step: .review, minutes: 5, item: .song(songB)),
            ],
            at: noon, calendar: DaySummaryFixture.calendar)
    }

    /// A rating whose write was rolled back, and never tried again, runs
    /// no song through on its day once the session ends, which summarizes
    /// the song the session played.
    @Test func aRatingRolledBackRunsNoSongThroughOnItsDay() throws {
        // Arrange: Song A played clean at 90, then Song B's run reviewed,
        // its rating's save refused
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(songA, songB)
        let session = try Self.songAThenAReviewOfSongB(in: journal)
        let song = try #require(session.orderedSteps.first)
        let review = try #require(session.orderedSteps.last)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: song, at: Self.noon + 30)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: review, at: Self.noon + 60)
        store.refusing {
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: Self.noon + 60,
                in: review)
        }

        // Act
        try DaySummaryFixture.end(session, in: journal)

        // Assert: Song A's day alone
        let summaries = try journal.daySummaries(of: session.person, days: Self.day...Self.day)
        #expect(
            summaries.songs == [
                SongDayKey(song: songA, day: Self.day): SongDayFacts(
                    practiced: true, fastestSpeed: 0.9, bestSpeed: 0.9, lastSpeed: 0.9)
            ])
        #expect(try journal.invariantViolations() == [])
    }

    /// A rating rolled back after its session ended runs no song through
    /// when a rep kept in the session after it folds the day, reading the
    /// session as it is in hand.
    @Test func aRatingRolledBackRunsNoSongThroughWhenItsSessionGrows() throws {
        // Arrange: Song A played clean at 80 and Song B's run reviewed, the
        // session ended, then the run's rating refused
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(songA, songB)
        let session = try Self.songAThenAReviewOfSongB(in: journal)
        let song = try #require(session.orderedSteps.first)
        let review = try #require(session.orderedSteps.last)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 80), in: song, at: Self.noon + 10)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: review, at: Self.noon + 60)
        try DaySummaryFixture.end(session, in: journal)
        store.refusing {
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: Self.noon + 60,
                in: review)
        }

        // Act: a rep at 90 kept in Song A's step, played before the end
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: song, at: Self.noon + 20)

        // Assert: Song A's day folded afresh, Song B's not run through
        let summaries = try journal.daySummaries(of: session.person, days: Self.day...Self.day)
        #expect(
            summaries.songs == [
                SongDayKey(song: songA, day: Self.day): SongDayFacts(
                    practiced: true, fastestSpeed: 0.9, bestSpeed: 0.9, lastSpeed: 0.9)
            ])
        #expect(try journal.invariantViolations() == [])
    }
}
