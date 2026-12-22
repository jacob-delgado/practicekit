import Foundation
import Journal
import Testing

/// A session's practiced time, the one figure the day's minutes, the
/// streak, the Journal page, Progress, Session Saved and reports read:
/// its time less its pauses and its tuning, which isn't practice.
@MainActor
struct PracticedTimeTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// Sam's session that tunes, then plays the song, begun at noon.
    private static func tuneThenSong(in journal: Journal) throws -> PracticeSession {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        return try journal.startSession(
            for: sam, song: nil, steps: [(.tune, 2), (.song, 10)], at: noon)
    }

    @Test func theTuningItsRunMeasuredIsLeftOut() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let session = try Self.tuneThenSong(in: journal)

        // Act: three minutes tuning, ten on the song, one paused
        try journal.end(
            session, as: .finished, at: Self.noon + 840,
            measured: .init(pausedSeconds: 60, tuningSeconds: 180, stepSeconds: [180, 600]))

        // Assert: ten minutes, not thirteen
        #expect(session.practicedSeconds == 600)
    }

    @Test func aSessionThatOnlyTunedIsNoPractice() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let session = try Self.tuneThenSong(in: journal)

        // Act: stopped two and a half minutes into tuning, which isn't
        // paced but was tuning still
        try journal.end(
            session, as: .stopped, at: Self.noon + 150,
            measured: .init(pausedSeconds: 0, tuningSeconds: 150, stepSeconds: [nil, nil]))

        // Assert
        #expect(session.practicedSeconds == 0)
    }

    @Test func aSessionLeftOpenLeavesOutItsTuneStepsSpan() throws {
        // Arrange: three minutes tuning, then the song until a rep at ten
        // past, and the app quit
        let journal = try Journal(storage: .inMemory)
        let session = try Self.tuneThenSong(in: journal)
        let (tune, song) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(tune, at: Self.noon)
        try journal.leave(tune, at: Self.noon + 180)
        try journal.enter(song, at: Self.noon + 180)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: song, at: Self.noon + 600)

        // Act
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 3_600)

        // Assert: seven minutes, not ten
        #expect(session.practicedSeconds == 420)
    }

    @Test func aSessionLeftOpenTunedNoLongerThanItRanUnpaused() throws {
        // Arrange: four minutes from entering Tune to leaving it, then the
        // song until a rep at five past, three and a third minutes paused,
        // and the app quit
        let journal = try Journal(storage: .inMemory)
        let session = try Self.tuneThenSong(in: journal)
        let (tune, song) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(tune, at: Self.noon)
        try journal.leave(tune, at: Self.noon + 240)
        try journal.enter(song, at: Self.noon + 240)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: song, at: Self.noon + 300)
        try journal.savePaused(session, seconds: 200)

        // Act
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 3_600)

        // Assert: its tuning is at most the 100 seconds it ran unpaused
        #expect(session.tuningSeconds == 100)
        #expect(session.practicedSeconds == 0)
    }

    @Test func aSessionFinishedWithoutItsRunLeavesOutItsTuneStepsSpan() throws {
        // Arrange: three minutes tuning, then ten on the song
        let journal = try Journal(storage: .inMemory)
        let session = try Self.tuneThenSong(in: journal)
        let (tune, song) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(tune, at: Self.noon)
        try journal.leave(tune, at: Self.noon + 180)
        try journal.enter(song, at: Self.noon + 180)

        // Act
        try journal.finish(session, at: Self.noon + 780, pausedSeconds: 0)

        // Assert
        #expect(session.practicedSeconds == 600)
    }
}
