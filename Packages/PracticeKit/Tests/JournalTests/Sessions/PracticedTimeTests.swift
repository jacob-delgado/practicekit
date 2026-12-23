import Foundation
import Journal
import Testing

/// A session's practiced time, the one figure the day's minutes, the
/// streak, the Journal page, Progress, Session Saved and reports read:
/// its time less its pauses and its tuning, which isn't practice; and its
/// planned minutes, which leave tuning out too, to compare with it.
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
        let journal = try Journal.inMemory()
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
        let journal = try Journal.inMemory()
        let session = try Self.tuneThenSong(in: journal)

        // Act: stopped two and a half minutes into tuning, which isn't
        // paced but was tuning still
        try journal.end(
            session, as: .stopped, at: Self.noon + 150,
            measured: .init(pausedSeconds: 0, tuningSeconds: 150, stepSeconds: [nil, nil]))

        // Assert
        #expect(session.practicedSeconds == 0)
    }

    @Test func thePlannedMinutesLeaveTuningOutAsThePracticedDo() throws {
        // Arrange: two minutes of Tune, thirteen of the song
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.tune, 2), (.song, 13)], at: Self.noon)

        // Act: tuned two minutes, practiced thirteen
        try journal.end(
            session, as: .finished, at: Self.noon + 900,
            measured: .init(pausedSeconds: 0, tuningSeconds: 120, stepSeconds: [nil, 780]))

        // Assert: 13 of 13, not 13 of 15
        #expect(session.plannedMinutes == 13)
        #expect(session.practicedSeconds == 780)
    }

    @Test func aSessionLeftOpenLeavesOutTheTuningKept() throws {
        // Arrange: three minutes tuning, kept as the song's step began,
        // then the song until a rep at ten past, and the app quit
        let journal = try Journal.inMemory()
        let session = try Self.tuneThenSong(in: journal)
        let (tune, song) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(tune, at: Self.noon)
        try journal.leave(tune, at: Self.noon + 180)
        try journal.enter(song, at: Self.noon + 180)
        try journal.saveTuning(session, seconds: 180)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: song, at: Self.noon + 600)

        // Act
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 3_600)

        // Assert: seven minutes, not ten
        #expect(session.practicedSeconds == 420)
    }

    @Test func aSessionLeftOpenAfterGoingBackToTuneLeavesOutOnlyItsTuning() throws {
        // Arrange: two minutes tuning, ten warming up, back to Tune for
        // one, then the song until a rep at twenty past, and the app quit
        let journal = try Journal.inMemory()
        let session = try Self.backToTune(in: journal)

        // Act
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 3_600)

        // Assert: seventeen minutes, not the seven left once the span from
        // first entering Tune to last leaving it is taken out
        #expect(session.practicedSeconds == 1_020)
    }

    @Test func aSessionLeftOpenInTuneAddsNoTuningFromThatVisit() throws {
        // Arrange: two minutes tuning, the song until a rep at ten past,
        // then back to Tune, and the app quit there
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.tune, 2), (.song, 10)], at: Self.noon)
        let (tune, song) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(tune, at: Self.noon)
        try journal.leave(tune, at: Self.noon + 120)
        try journal.enter(song, at: Self.noon + 120)
        try journal.saveTuning(session, seconds: 120)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: song, at: Self.noon + 600)
        try journal.leave(song, at: Self.noon + 600)
        try journal.enter(tune, at: Self.noon + 600)

        // Act
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 3_600)

        // Assert: it ends as Tune was entered again, so eight minutes
        #expect(session.endedAt == Self.noon + 600)
        #expect(session.practicedSeconds == 480)
    }

    @Test func aSessionFinishedWithoutItsRunLeavesOutTheTuningKept() throws {
        // Arrange: two minutes tuning, ten warming up, back to Tune for
        // one, then the song
        let journal = try Journal.inMemory()
        let session = try Self.backToTune(in: journal)

        // Act
        try journal.finish(session, at: Self.noon + 1_200, pausedSeconds: 0)

        // Assert
        #expect(session.practicedSeconds == 1_020)
    }

    /// Sam's session that tunes for two minutes from noon, warms up for
    /// ten, goes back to Tune for one, then plays the song until a rep at
    /// twenty past, the tuning kept at each move as the app keeps it.
    private static func backToTune(in journal: Journal) throws -> PracticeSession {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.tune, 2), (.warmUp, 10), (.song, 10)], at: noon)
        let (tune, warmUp, song) =
            (session.orderedSteps[0], session.orderedSteps[1], session.orderedSteps[2])
        try journal.enter(tune, at: noon)
        try journal.leave(tune, at: noon + 120)
        try journal.enter(warmUp, at: noon + 120)
        try journal.saveTuning(session, seconds: 120)
        try journal.leave(warmUp, at: noon + 720)
        try journal.enter(tune, at: noon + 720)
        try journal.saveTuning(session, seconds: 120)
        try journal.leave(tune, at: noon + 780)
        try journal.enter(song, at: noon + 780)
        try journal.saveTuning(session, seconds: 180)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: song, at: noon + 1_200)
        return session
    }
}
