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
    /// Friday, December 4, 2026, 00:00 UTC.
    private static let day = Date(timeIntervalSince1970: 1_796_342_400)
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
    /// In Kai's session on it, which plays it in none of its own steps:
    /// hearing it clean at 95, a review of it clean at 60, and a review
    /// of another song clean at 99. In Mia's session on no song, a nil
    /// link beside the scan of the song's sessions: its song step clean
    /// at 99% of full speed, no song's.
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
        let kai = try journal.addPerson(named: "Kai", role: .student)
        let kais = try journal.startSession(
            for: kai, song: harborRoad,
            steps: [
                .init(step: .hearIt, minutes: 5),
                .init(step: .review, minutes: 5, item: .song(harborRoad)),
                .init(step: .review, minutes: 5, item: .song(morningLight)),
            ],
            at: day)
        for (step, tempo) in zip(kais.orderedSteps, [95, 60, 99]) {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: tempo), in: step, at: day)
        }
        let mia = try journal.addPerson(named: "Mia", role: .student)
        let mias = try journal.startSession(
            for: mia, song: nil, steps: [.init(step: .song, minutes: 5)], at: day)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(speed: 0.99), in: mias.orderedSteps[0],
            at: day)
    }

    @Test func theBestCleanRunOnTheSongIsAnyonesFastest() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight, paperBoats)
        try Self.harborRoadRuns(journal)

        // Act
        let best = try await journal.tempoMoves(ofSong: harborRoad, between: {}).bestCleanSpeed

        // Assert: the review's 88 of 100; not the miss at 90, the scale's
        // 120, the hearing at 95 or the other song's review at 99
        #expect(best == 0.88)
    }

    @Test func aSongWithNoCleanRunsHasNoBestTempo() async throws {
        // Arrange: only runs on another song
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight, paperBoats)
        try Self.harborRoadRuns(journal)

        // Act
        let best = try await journal.tempoMoves(ofSong: paperBoats, between: {}).bestCleanSpeed

        // Assert
        #expect(best == nil)
    }

    @Test func aCorrectionChangesHowTheRunsWithASpeedAndTheTempoGoalsRead() async throws {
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
        let moved = try await journal.tempoMoves(ofSong: harborRoad, between: {}).moved

        // Assert: 70, 84, 76, 90, 88 and the review at 60 in a session on
        // the song, once; and the goals at 92 and on the verse
        #expect(moved == 8)
    }

    @Test func aLongHistoryIsCountedInPartsWithATurnBetweenEach() async throws {
        // Arrange: 301 sessions on the song, a clean run at 80 in each,
        // and its best, 90, in the last
        let journal = try Journal.uncheckedInMemory(knowing: harborRoad, morningLight, paperBoats)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for index in 0..<301 {
            try Self.practice(
                journal, sam, song: harborRoad, steps: [.init(step: .song, minutes: 10)],
                tempos: [index == 300 ? 90 : 80])
        }
        var turns = 0

        // Act
        let moves = try await journal.tempoMoves(ofSong: harborRoad) { turns += 1 }

        // Assert: a turn before each of the two scans of the household's
        // sessions and review steps, two parts of sessions, then the
        // reviews and goals
        #expect(moves.moved == 301 && moves.bestCleanSpeed == 0.9)
        #expect(turns == 5)
    }
}
