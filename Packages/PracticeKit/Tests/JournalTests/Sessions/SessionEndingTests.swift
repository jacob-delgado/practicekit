import Foundation
import Journal
import PracticeVocabulary
import Testing

@MainActor
struct SessionEndingTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    private static func session(
        _ journal: Journal, for person: Person, steps: [SessionStep.Plan]? = nil,
        at date: Date = noon
    ) throws -> PracticeSession {
        try journal.startSession(
            for: person, song: nil,
            steps: steps ?? [.init(step: .warmUp, minutes: 4), .init(step: .scale, minutes: 6)],
            at: date)
    }

    @Test func endingKeepsHowItEndedAndOnlyTheStepTimesKnown() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam)

        // Act: stopped in the second step, which isn't paced
        try journal.end(
            session, as: .stopped, at: Self.noon + 300,
            measured: .init(pausedSeconds: 20, tuningSeconds: 0, stepSeconds: [250, nil]))

        // Assert
        #expect(session.state == .ended(.stopped, at: Self.noon + 300))
        #expect(session.pausedSeconds == 20)
        #expect(session.orderedSteps.map(\.actualSeconds) == [250, nil])
    }

    @Test func aSessionEndsOnce() throws {
        // Arrange: stopped at five minutes, its steps paced
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam)
        try journal.end(
            session, as: .stopped, at: Self.noon + 300,
            measured: .init(pausedSeconds: 20, tuningSeconds: 0, stepSeconds: [200, 80]))

        // Act & Assert
        #expect(throws: Journal.Failure.sessionEnded) {
            try journal.end(
                session, as: .finished, at: Self.noon + 600,
                measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [240, 360]))
        }

        // Assert: as it first ended
        #expect(session.state == .ended(.stopped, at: Self.noon + 300))
        #expect(session.pausedSeconds == 20)
        #expect(session.orderedSteps.map(\.actualSeconds) == [200, 80])
    }

    /// The scale step planned on F major, after tuning.
    private static let fMajorStep: [SessionStep.Plan] = [
        .init(step: .tune, minutes: 1),
        .init(step: .scale, minutes: 4, item: .scale(id: "5-major-3")),
    ]

    @Test func aStepWorkingOnSomethingElseKeepsWhatItBecame() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam, steps: Self.fMajorStep)

        // Act: changed in the step to D Dorian
        try journal.change(stepAt: 1, of: session, to: .scale(id: "2-dorian-1"))

        // Assert
        #expect(session.orderedSteps.last?.item == .scale(id: "2-dorian-1"))
    }

    @Test func aStepChangedAfterItsRunsIsLeftOnNoOneItem() throws {
        // Arrange: F major's runs played in the scale step
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam, steps: Self.fMajorStep)
        let step = try #require(session.orderedSteps.last)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .metronome(bpm: 80), in: step, at: Self.noon + 120)

        // Act: changed in the step to D Dorian
        try journal.change(stepAt: 1, of: session, to: .scale(id: "2-dorian-1"))

        // Assert: F major's run isn't D Dorian's, nor F major's alone
        #expect(step.item == nil)
        #expect(step.itemID == nil)
    }

    @Test func aStepPlannedOnNoItemKeepsTheOneItIsGiven() throws {
        // Arrange: a scale step on the path's scale, none known
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, for: sam)

        // Act
        try journal.change(stepAt: 1, of: session, to: .scale(id: "2-dorian-1"))

        // Assert
        #expect(session.orderedSteps.last?.item == .scale(id: "2-dorian-1"))
    }

    @Test func anUnfinishedSessionIsEndedAtItsLastActivityAsInterrupted() throws {
        // Arrange: a session left open with a rep at 7 minutes, and one
        // started after the cutoff, still running
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let left = try Self.session(journal, for: sam)
        let step = try #require(left.orderedSteps.first)
        try journal.enter(step, at: Self.noon + 60)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: step, at: Self.noon + 420)
        let live = try Self.session(journal, for: sam, at: Self.noon + 3_600)

        // Act
        let ended = try journal.endUnfinishedSessions(startedBefore: Self.noon + 1_800)

        // Assert: what was practiced counts; nothing is paced
        #expect(ended == 1)
        #expect(left.state == .ended(.interrupted, at: Self.noon + 420))
        #expect(live.state == .running)
        #expect(left.orderedSteps.allSatisfy { $0.actualSeconds == nil })
        #expect(
            try journal.sessions(for: sam, in: DateInterval(start: Self.noon, duration: 7_200))
                .count == 1)
    }

    @Test func anUnfinishedSessionDoesntCountItsSavedPausesAsPractice() throws {
        // Arrange: a rep at 5 minutes, an hour's pause saved on resuming,
        // and a rep at 66 minutes; then the app quit
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let left = try Self.session(journal, for: sam)
        let step = try #require(left.orderedSteps.first)
        try journal.enter(step, at: Self.noon)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: step, at: Self.noon + 300)
        try journal.savePaused(left, seconds: 3_600)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: step, at: Self.noon + 3_960)

        // Act
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 7_200)

        // Assert: six minutes practiced, not 66
        #expect(left.practicedSeconds == 360)
    }

    @Test func endingASessionOnASongTellsOfPracticeOnIt() throws {
        // Arrange: Sam's session on a song, and Alex's on none
        let song = SongID()
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let sams = try journal.startSession(
            for: sam, song: song, steps: [.init(step: .song, minutes: 10)], at: Self.noon)
        let alexs = try Self.session(journal, for: alex)

        // Act
        let told = try SongTimeChange.told(on: song) {
            try journal.end(
                sams, as: .stopped, at: Self.noon + 300,
                measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: []))
            try journal.finish(alexs, at: Self.noon + 300, pausedSeconds: 0)
        }

        // Assert
        #expect(told == [SongTimeChange(person: sam.id, song: song, change: .practiced)])
    }

    @Test func endingTheSessionsLeftOpenTellsOfEach() throws {
        // Arrange: two of Sam's sessions on a song left open
        let song = SongID()
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for start in [Self.noon, Self.noon + 3_600] {
            _ = try journal.startSession(
                for: sam, song: song, steps: [.init(step: .song, minutes: 10)], at: start)
        }

        // Act
        let told = try SongTimeChange.told(on: song) {
            try journal.endUnfinishedSessions(startedBefore: Self.noon + 7_200)
        }

        // Assert
        let practiced = SongTimeChange(person: sam.id, song: song, change: .practiced)
        #expect(told == [practiced, practiced])
    }

    @Test func theSessionsLeftOpenEndOldestFirst() throws {
        // Arrange: Sam's sessions on three songs left open, begun at 40,
        // 0 and 20 minutes past noon, in that order
        let songs = [SongID(), SongID(), SongID()]
        let journal = try Journal.inMemory(knowing: songs[0], songs[1], songs[2])
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (song, minutes) in zip(songs, [40.0, 0, 20]) {
            _ = try journal.startSession(
                for: sam, song: song, steps: [.init(step: .song, minutes: 10)],
                at: Self.noon + minutes * 60)
        }

        // Act
        let told = try SongTimeChange.told(on: songs) {
            try journal.endUnfinishedSessions(startedBefore: Self.noon + 7_200)
        }

        // Assert: noon's first, then twenty past, then forty past
        #expect(told.map(\.song) == [songs[1], songs[2], songs[0]])
    }
}
