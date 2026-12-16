import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()

/// Undoing a correction of a song's tempo puts back exactly what it moved,
/// which moving it back by the opposite change doesn't: 91 halves to 46,
/// which doubles to 92. What was kept at the new tempo since moves back.
@MainActor
struct SongTempoUndoTests {
    private static let day = Date(timeIntervalSince1970: 1_796_342_400)  // 2026-12-07 00:00 UTC
    /// Harbor Road and its verse, as goals and reviews name them.
    private static let harborRoadItems: Set<String> = [
        PracticeItem.song(harborRoad).key, "section:verse",
    ]

    /// Harbor Road found at 184 and halved.
    private static var halving: FullSpeedChange {
        get throws { try #require(FullSpeedChange(from: 184, to: 92)) }
    }

    private struct DiskFull: Error {}

    /// A disk that can fill up: saves fail while it is full.
    private final class Disk {
        var isFull = false
    }

    /// A finished session on Harbor Road in which `person` played the whole
    /// song clean at each of `tempos`.
    private static func practice(
        _ journal: Journal, _ person: Person, tempos: [Int]
    ) throws -> PracticeSession {
        let session = try journal.startSession(
            for: person, plannedMinutes: 20, song: harborRoad,
            steps: [.init(kind: .song, minutes: 10)], at: day)
        for (index, tempo) in tempos.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: tempo, in: session.orderedSteps[0],
                at: day + Double(index + 1))
        }
        try journal.finish(session, at: day + 1_200, pausedSeconds: 0)
        return session
    }

    /// `person`'s goal of five clean in a row through Harbor Road at
    /// `tempo`.
    private static func tempoGoal(
        _ journal: Journal, _ person: Person, at tempo: Int
    ) throws -> Goal {
        try journal.addGoal(
            "Harbor Road: 5 clean in a row at \(tempo) BPM", kind: .tempo, target: tempo,
            item: PracticeItem.song(harborRoad).key, source: .person, for: person, on: day)
    }

    /// The session's rep tempos, in order.
    private static func tempos(_ session: PracticeSession) -> [Int?] {
        session.orderedSteps.flatMap { $0.orderedReps.map(\.tempoBPM) }
    }

    @Test func undoingAHalvingPutsBackAnOddTempoExactly() throws {
        // Arrange: 91 halves to 46, which would double back to 92
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.practice(journal, sam, tempos: [184, 91])
        let moved = try journal.rescaleTempos(
            ofSong: harborRoad, items: Self.harborRoadItems, by: Self.halving,
            recordedBefore: .now)

        // Act
        try journal.restoreTempos(moved, recordedBefore: .now)

        // Assert
        #expect(Self.tempos(session) == [184, 91])
    }

    @Test func undoingPutsBackATempoGoalsWordsAndTarget() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let goal = try Self.tempoGoal(
            journal, try journal.addPerson(named: "Sam", role: .student), at: 91)
        let moved = try journal.rescaleTempos(
            ofSong: harborRoad, items: Self.harborRoadItems, by: Self.halving,
            recordedBefore: .now)

        // Act
        try journal.restoreTempos(moved, recordedBefore: .now)

        // Assert
        #expect(try journal.targets(of: [goal])[goal.id] == 91)
        #expect(goal.text == "Harbor Road: 5 clean in a row at 91 BPM")
    }

    @Test func aRunPlayedAfterTheCorrectionMovesBackWithTheSongOnUndo() throws {
        // Arrange: a run at 184 halved to 92, then one played at the new
        // full speed, 92
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let before = try Self.practice(journal, sam, tempos: [184])
        let moved = try journal.rescaleTempos(
            ofSong: harborRoad, items: Self.harborRoadItems, by: Self.halving,
            recordedBefore: .now)
        let after = try Self.practice(journal, sam, tempos: [92])

        // Act
        try journal.restoreTempos(moved, recordedBefore: .now)

        // Assert: both at full speed again, as the song is back at 184
        #expect(Self.tempos(before) == [184])
        #expect(Self.tempos(after) == [184])
    }

    @Test func aRunPlayedAfterTheTempoWasPutBackStaysAsItWas() throws {
        // Arrange: a run at 184 halved to 92; the song's tempo put back at
        // 184 an hour later, its runs not yet; then a run played at 184
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let before = try Self.practice(journal, sam, tempos: [184])
        let moved = try journal.rescaleTempos(
            ofSong: harborRoad, items: Self.harborRoadItems, by: Self.halving,
            recordedBefore: .now)
        let putBack = Self.day + 3_600
        let after = try journal.startSession(
            for: sam, plannedMinutes: 20, song: harborRoad,
            steps: [.init(kind: .song, minutes: 10)], at: putBack + 60)
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: 184, in: after.orderedSteps[0],
            at: putBack + 61)

        // Act
        try journal.restoreTempos(moved, recordedBefore: putBack)

        // Assert
        #expect(Self.tempos(before) == [184])
        #expect(Self.tempos(after) == [184])
    }

    @Test func aTempoGoalSetAfterTheTempoWasPutBackStaysWhileOneSetBeforeMovesBack() throws {
        // Arrange: the song halved, a goal at 92 set; then its tempo put
        // back at 184, its runs not yet, and a goal at 184 set
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let moved = try journal.rescaleTempos(
            ofSong: harborRoad, items: Self.harborRoadItems, by: Self.halving,
            recordedBefore: .now)
        let before = try Self.tempoGoal(journal, sam, at: 92)
        let after = try Self.tempoGoal(journal, sam, at: 184)

        // Act: the runs follow the tempo put back as the second goal was set
        try journal.restoreTempos(moved, recordedBefore: after.createdAt)

        // Assert
        let targets = try journal.targets(of: [before, after])
        #expect(targets[before.id] == 184)
        #expect(targets[after.id] == 184)
    }

    @Test func undoingAfterARunAndGoalWereDeletedPutsBackTheRest() throws {
        // Arrange: Sam's and Ana's runs and goals moved, then Ana removed
        // with everything that is hers
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let samsRuns = try Self.practice(journal, sam, tempos: [91])
        let samsGoal = try Self.tempoGoal(journal, sam, at: 91)
        _ = try Self.practice(journal, ana, tempos: [91])
        _ = try Self.tempoGoal(journal, ana, at: 91)
        let moved = try journal.rescaleTempos(
            ofSong: harborRoad, items: Self.harborRoadItems, by: Self.halving,
            recordedBefore: .now)
        try journal.remove(ana)

        // Act
        try journal.restoreTempos(moved, recordedBefore: .now)

        // Assert
        #expect(Self.tempos(samsRuns) == [91])
        #expect(try journal.targets(of: [samsGoal])[samsGoal.id] == 91)
        #expect(samsGoal.text == "Harbor Road: 5 clean in a row at 91 BPM")
    }

    @Test func anUndoThatCantBeSavedLeavesTheCorrection() throws {
        // Arrange
        let disk = Disk()
        let journal = try Journal(storage: .inMemory) {
            if disk.isFull { throw DiskFull() }
        }
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.practice(journal, sam, tempos: [91])
        let goal = try Self.tempoGoal(journal, sam, at: 91)
        let moved = try journal.rescaleTempos(
            ofSong: harborRoad, items: Self.harborRoadItems, by: Self.halving,
            recordedBefore: .now)
        disk.isFull = true

        // Act
        #expect(throws: Journal.Failure.closed) {
            try journal.restoreTempos(moved, recordedBefore: .now)
        }

        // Assert
        #expect(Self.tempos(session) == [46])
        #expect(try journal.targets(of: [goal])[goal.id] == 46)
        #expect(goal.text == "Harbor Road: 5 clean in a row at 46 BPM")
    }
}
