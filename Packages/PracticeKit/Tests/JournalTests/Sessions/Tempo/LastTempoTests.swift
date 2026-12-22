import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// The tempo a session's song was last played at: what its rating asked
/// about, said again beside the rating in the journal.
@MainActor
struct LastTempoTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)

    /// A session in `journal` of `steps`, on Song A unless `song` is nil.
    private static func session(
        in journal: Journal, song: SongID? = songA,
        steps: [(step: MethodStep, minutes: Int)] = [(.song, 10), (.song, 10)]
    ) throws -> PracticeSession {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        return try journal.startSession(
            for: sam, song: song, steps: steps, at: monday)
    }

    /// Plays a clean rep at each of `tempos` in `steps`, a minute apart.
    private static func play(
        _ tempos: [(step: Int, bpm: Int?)], in session: PracticeSession, journal: Journal
    ) throws {
        let steps = session.orderedSteps
        for (minute, rep) in tempos.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .played(atBPM: rep.bpm, in: steps[rep.step]),
                in: steps[rep.step],
                at: monday + Double(minute + 1) * 60)
        }
    }

    @Test func theLastRunWithATempoGivesIt() throws {
        // Arrange: 80 in the first step, 84 in the second, then a run with
        // the click off
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(in: journal)
        try Self.play([(0, 80), (1, 84), (1, nil)], in: session, journal: journal)

        // Act
        let tempo = session.songTempoBPM

        // Assert
        #expect(tempo == 84)
    }

    @Test func aWarmUpPlayedLaterIsntTheSongs() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(in: journal, steps: [(.song, 10), (.warmUp, 5)])
        try Self.play([(0, 80), (1, 120)], in: session, journal: journal)

        // Act
        let tempo = session.songTempoBPM

        // Assert
        #expect(tempo == 80)
    }

    @Test func eyesClosedPlayedSlowerLeavesTheSongStepsTempo() throws {
        // Arrange: the song at 84, then with eyes closed at 72
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(in: journal, steps: [(.song, 10), (.eyesClosed, 5)])
        try Self.play([(0, 84), (1, 72)], in: session, journal: journal)

        // Act
        let tempo = session.songTempoBPM

        // Assert
        #expect(tempo == 84)
    }

    @Test func eyesClosedAloneGivesItsTempo() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(in: journal, steps: [(.song, 10), (.eyesClosed, 5)])
        try Self.play([(1, 72)], in: session, journal: journal)

        // Act
        let tempo = session.songTempoBPM

        // Assert
        #expect(tempo == 72)
    }

    @Test func runsWithoutATempoGiveNone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(in: journal)
        try Self.play([(0, nil)], in: session, journal: journal)

        // Act
        let tempo = session.songTempoBPM

        // Assert
        #expect(tempo == nil)
    }

    @Test func aSessionWithoutASongHasNone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(in: journal, song: nil, steps: [(.warmUp, 5)])
        try Self.play([(0, 120)], in: session, journal: journal)

        // Act
        let tempo = session.songTempoBPM

        // Assert
        #expect(tempo == nil)
    }
}
