import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()
/// The song "Morning Light" names in these tests.
private let morningLight = SongID()
/// The song "Paper Boats" names in these tests.
private let paperBoats = SongID()

/// What correcting a song's tempo reads before it is made: the best clean
/// run on the song, and how many tempos read anew by it.
@MainActor
struct SongTempoBeforeCorrectionTests {
    private static let day = Date(timeIntervalSince1970: 1_796_342_400)  // 2026-12-07 00:00 UTC
    /// A finished session on `song` in which each of `steps` played a clean
    /// rep at each of `tempos`.
    private static func practice(
        _ journal: Journal, _ person: Person, song: SongID?, steps: [SessionStep.Plan],
        tempos: [Int]
    ) throws {
        let session = try journal.startSession(
            for: person, song: song, steps: steps, at: day)
        for step in session.orderedSteps {
            for (index, tempo) in tempos.enumerated() {
                try journal.recordRep(
                    clean: true, coldRun: false, tempo: .song(atBPM: tempo), in: step,
                    at: day + Double(index + 1))
            }
        }
        try journal.finish(session, at: day + 1_200, pausedSeconds: 0)
    }

    /// Sam's whole song clean at 70 and 84, Ana's eyes closed clean at 76
    /// and missed at 90, a review of the song in another song's session
    /// clean at 88, and a scale to the metronome at 120 in a session on it.
    private static func harborRoadRuns(_ journal: Journal) throws {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        try practice(
            journal, sam, song: harborRoad, steps: [.init(step: .song, minutes: 10)],
            tempos: [70, 84])
        let anas = try journal.startSession(
            for: ana, song: harborRoad,
            steps: [.init(step: .eyesClosed, minutes: 5), .init(step: .scale, minutes: 5)],
            at: day)
        let (eyesClosed, scale) = (anas.orderedSteps[0], anas.orderedSteps[1])
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 76), in: eyesClosed, at: day)
        try journal.recordRep(
            clean: false, coldRun: false, tempo: .song(atBPM: 90), in: eyesClosed, at: day + 1)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: eyesClosed, at: day + 2)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .metronome(bpm: 120), in: scale, at: day + 3)
        try practice(
            journal, sam, song: morningLight,
            steps: [
                .init(
                    step: .review, minutes: 5, item: .song(harborRoad))
            ],
            tempos: [88])
    }

    @Test func theBestCleanRunOnTheSongIsAnyonesFastest() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight, paperBoats)
        try Self.harborRoadRuns(journal)

        // Act
        let best = try journal.bestCleanSpeed(ofSong: harborRoad)

        // Assert: the review's 88 of 100; not the miss at 90 or the scale's 120
        #expect(best == 0.88)
    }

    @Test func aSongWithNoCleanRunsHasNoBestTempo() throws {
        // Arrange: only runs on another song
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight, paperBoats)
        try Self.harborRoadRuns(journal)

        // Act
        let best = try journal.bestCleanSpeed(ofSong: paperBoats)

        // Assert
        #expect(best == nil)
    }

    @Test func aCorrectionChangesHowTheRunsWithASpeedAndTheTempoGoalsRead() throws {
        // Arrange: five runs with a tempo, a tempo goal on the song and one
        // on its verse, a streak goal, and tempo goals on another song and
        // on its chorus
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight, paperBoats)
        try Self.harborRoadRuns(journal)
        let verse = try journal.section("Verse", of: harborRoad)
        let otherChorus = try journal.section("Chorus", of: morningLight)
        let lee = try journal.addPerson(named: "Lee", role: .student)
        for aim in [
            Goal.Aim.tempo(.speed(0.92), on: .song(harborRoad)),
            .tempo(.speed(0.8), on: .section(id: verse)),
            .streak(count: 8, on: .song(harborRoad)),
            .tempo(.speed(0.9), on: .song(morningLight)),
            .tempo(.speed(0.7), on: .section(id: otherChorus)),
        ] {
            try journal.addGoal(aim, source: .person, for: lee, on: Self.day)
        }

        // Act
        let moved = try journal.tempoValuesMoved(bySong: harborRoad)

        // Assert: 70, 84, 76, 90 and 88, and the goals at 92 and on the verse
        #expect(moved == 7)
    }
}
