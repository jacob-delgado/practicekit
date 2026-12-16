import Foundation
import Journal
import Testing

/// Correcting a song's tempo moves what was kept at the old one, so a run
/// at half the old tempo is still half speed.
@MainActor
struct SongTempoTests {
    private static let day = Date(timeIntervalSince1970: 1_796_342_400)  // 2026-12-07 00:00 UTC
    /// Harbor Road and its verse, as goals and reviews name them.
    private static let harborRoad: Set<String> = ["song:Harbor Road", "section:verse"]

    /// Harbor Road found at 184 and halved, or at 92 and doubled.
    private static var halving: FullSpeedChange {
        get throws { try #require(FullSpeedChange(from: 184, to: 92)) }
    }
    private static var doubling: FullSpeedChange {
        get throws { try #require(FullSpeedChange(from: 92, to: 184)) }
    }

    private struct DiskFull: Error {}

    /// A disk that can fill up: saves fail while it is full.
    private final class Disk {
        var isFull = false
    }

    /// A finished session on `song` in which each of `steps` played a clean
    /// rep at each of `tempos`.
    private static func practice(
        _ journal: Journal, _ person: Person, song: String?, steps: [SessionStep.Plan],
        tempos: [Int]
    ) throws -> PracticeSession {
        let session = try journal.startSession(
            for: person, plannedMinutes: 20, songPath: song, steps: steps, at: day)
        for step in session.orderedSteps {
            for (index, tempo) in tempos.enumerated() {
                try journal.recordRep(
                    clean: true, coldRun: false, tempoBPM: tempo, in: step,
                    at: day + Double(index + 1))
            }
        }
        try journal.finish(session, at: day + 1_200, pausedSeconds: 0)
        return session
    }

    /// Each step's rep tempos, in order.
    private static func tempos(_ session: PracticeSession) -> [[Int?]] {
        session.orderedSteps.map { $0.orderedReps.map(\.tempoBPM) }
    }

    @Test(arguments: [
        (old: 92, new: 46, tempos: [92, 91, 46, 100], moved: [46, 45, 23, 50]),
        (old: 92, new: 185, tempos: [92, 91, 46], moved: [185, 183, 93]),
        (old: 120, new: 40, tempos: [120, 119, 60], moved: [40, 39, 20]),
    ])
    func aTempoMovesInProportionButNeverAcrossFullSpeed(
        old: Int, new: Int, tempos: [Int], moved: [Int]
    ) throws {
        // Arrange: a song found at 92.4 (full speed 92) halved or doubled
        // (184.8, full speed 185), or at 120 taken for a third of it
        let change = try #require(FullSpeedChange(from: old, to: new))

        // Act
        let movedTempos = tempos.map(change.moved)

        // Assert: below full speed stays below it; at or past it, at or past
        #expect(movedTempos == moved)
    }

    @Test(arguments: [(old: 92, new: 92), (old: 0, new: 92), (old: 92, new: 0)])
    func aFullSpeedThatDoesntChangeMovesNothing(old: Int, new: Int) {
        // Act
        let change = FullSpeedChange(from: old, to: new)

        // Assert
        #expect(change == nil)
    }

    @Test func halvingASongsTempoHalvesItsRunsSoHalfSpeedStaysHalfSpeed() throws {
        // Arrange: the whole song and its verse, each at 184, the tempo
        // found, and at 92, half speed
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.practice(
            journal, sam, song: "Harbor Road",
            steps: [
                .init(kind: .song, minutes: 10),
                .init(kind: .song, minutes: 10, title: "Verse", item: .section(id: "verse")),
            ],
            tempos: [184, 92])

        // Act
        try journal.rescaleTempos(
            ofSong: "Harbor Road", items: Self.harborRoad, by: Self.halving,
            recordedBefore: .now)

        // Assert
        #expect(Self.tempos(session) == [[92, 46], [92, 46]])
    }

    @Test func everyonesRunsOnTheSongMove() throws {
        // Arrange: the song is the library's, shared by everyone
        let journal = try Journal(storage: .inMemory)
        let sessions = try ["Sam", "Ana"].map { name in
            try Self.practice(
                journal, try journal.addPerson(named: name, role: .student),
                song: "Harbor Road", steps: [.init(kind: .eyesClosed, minutes: 5)],
                tempos: [90])
        }

        // Act
        try journal.rescaleTempos(
            ofSong: "Harbor Road", items: Self.harborRoad, by: Self.doubling,
            recordedBefore: .now)

        // Assert
        #expect(sessions.map(Self.tempos) == [[[180]], [[180]]])
    }

    @Test func anotherSongsRunsAndTheClicksTemposAreUntouched() throws {
        // Arrange: a scale and a warm-up to the click in a session on the
        // song, and a session on another song
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let clicks = try Self.practice(
            journal, sam, song: "Harbor Road",
            steps: [.init(kind: .warmUp, minutes: 5), .init(kind: .scale, minutes: 5)],
            tempos: [60, 80])
        let other = try Self.practice(
            journal, sam, song: "Morning Light", steps: [.init(kind: .song, minutes: 10)],
            tempos: [76])

        // Act
        try journal.rescaleTempos(
            ofSong: "Harbor Road", items: Self.harborRoad, by: Self.halving,
            recordedBefore: .now)

        // Assert
        #expect(Self.tempos(clicks) == [[60, 80], [60, 80]])
        #expect(Self.tempos(other) == [[76]])
    }

    @Test func aReviewOfTheSongMovesInAnotherSongsSession() throws {
        // Arrange: a session on Morning Light that reviews Harbor Road, then
        // a scale
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.practice(
            journal, sam, song: "Morning Light",
            steps: [
                .init(
                    kind: .review, minutes: 5, title: "Harbor Road",
                    item: .song(path: "Harbor Road")),
                .init(kind: .review, minutes: 5, title: "C major", item: .scale(id: "c-major-1")),
                .init(kind: .song, minutes: 10),
            ],
            tempos: [120])

        // Act
        try journal.rescaleTempos(
            ofSong: "Harbor Road", items: Self.harborRoad, by: Self.halving,
            recordedBefore: .now)

        // Assert
        #expect(Self.tempos(session) == [[60], [120], [120]])
    }

    @Test func tempoGoalsOnTheSongOrItsPartsMoveWithTheirWords() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let goals = try [
            ("Harbor Road: 5 clean in a row at 92 BPM", Goal.Kind.tempo, 92, "song:Harbor Road"),
            ("Harbor Road, Verse: 5 clean in a row at 80 BPM", .tempo, 80, "section:verse"),
            ("Harbor Road: 8 clean in a row", .streak, 8, "song:Harbor Road"),
            ("Morning Light: 5 clean in a row at 76 BPM", .tempo, 76, "song:Morning Light"),
        ].map { text, kind, target, item in
            try journal.addGoal(
                text, kind: kind, target: target, item: item, source: .person, for: sam,
                on: Self.day)
        }

        // Act
        try journal.rescaleTempos(
            ofSong: "Harbor Road", items: Self.harborRoad, by: Self.doubling,
            recordedBefore: .now)

        // Assert: the streak's count and the other song's goal stay
        let targets = try journal.targets(of: goals)
        #expect(goals.map { targets[$0.id] } == [184, 160, 8, 76])
        #expect(
            goals.map(\.text) == [
                "Harbor Road: 5 clean in a row at 184 BPM",
                "Harbor Road, Verse: 5 clean in a row at 160 BPM",
                "Harbor Road: 8 clean in a row",
                "Morning Light: 5 clean in a row at 76 BPM",
            ])
    }

    @Test func aTempoGoalJustUnderFullSpeedStaysUnderIt() throws {
        // Arrange: a goal one BPM under the 184 found
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let goal = try journal.addGoal(
            "Harbor Road: 5 clean in a row at 183 BPM", kind: .tempo, target: 183,
            item: "song:Harbor Road", source: .person, for: sam, on: Self.day)

        // Act
        try journal.rescaleTempos(
            ofSong: "Harbor Road", items: Self.harborRoad, by: Self.halving,
            recordedBefore: .now)

        // Assert: 91.5 would round up to full speed, 92
        #expect(try journal.targets(of: [goal])[goal.id] == 91)
        #expect(goal.text == "Harbor Road: 5 clean in a row at 91 BPM")
    }

    @Test func aRunPlayedAfterTheTempoChangedIsLeftAsItIs() throws {
        // Arrange: a run at full speed as found, 184, then, once the song
        // had its new tempo but before its runs moved, one at the new 92
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.practice(
            journal, sam, song: "Harbor Road", steps: [.init(kind: .song, minutes: 10)],
            tempos: [184, 92])
        let tempoChanged = Self.day + 1.5

        // Act
        try journal.rescaleTempos(
            ofSong: "Harbor Road", items: Self.harborRoad, by: Self.halving,
            recordedBefore: tempoChanged)

        // Assert: both at full speed; the later one isn't halved again
        #expect(Self.tempos(session) == [[92, 92]])
    }

    @Test func aTempoGoalSetAfterTheTempoChangedIsLeftAsItIs() throws {
        // Arrange: a goal set at the new tempo, 92, after it changed
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let tempoChanged = Date.now
        let goal = try journal.addGoal(
            "Harbor Road: 5 clean in a row at 92 BPM", kind: .tempo, target: 92,
            item: "song:Harbor Road", source: .person, for: sam, on: Self.day)

        // Act
        try journal.rescaleTempos(
            ofSong: "Harbor Road", items: Self.harborRoad, by: Self.halving,
            recordedBefore: tempoChanged)

        // Assert
        #expect(try journal.targets(of: [goal])[goal.id] == 92)
        #expect(goal.text == "Harbor Road: 5 clean in a row at 92 BPM")
    }

    @Test func aRescaleThatCantBeSavedLeavesEverythingAsItWas() throws {
        // Arrange
        let disk = Disk()
        let journal = try Journal(storage: .inMemory) {
            if disk.isFull { throw DiskFull() }
        }
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.practice(
            journal, sam, song: "Harbor Road", steps: [.init(kind: .song, minutes: 10)],
            tempos: [184])
        let goal = try journal.addGoal(
            "Harbor Road: 5 clean in a row at 184 BPM", kind: .tempo, target: 184,
            item: "song:Harbor Road", source: .person, for: sam, on: Self.day)
        disk.isFull = true

        // Act
        #expect(throws: Journal.Failure.closed) {
            try journal.rescaleTempos(
                ofSong: "Harbor Road", items: Self.harborRoad, by: Self.halving,
                recordedBefore: .now)
        }

        // Assert
        #expect(Self.tempos(session) == [[184]])
        #expect(try journal.targets(of: [goal])[goal.id] == 184)
        #expect(goal.text == "Harbor Road: 5 clean in a row at 184 BPM")
    }

    // MARK: Before a correction

    /// Sam's whole song clean at 70 and 84, Ana's eyes closed clean at 76
    /// and missed at 90, a review of the song in another song's session
    /// clean at 88, and a scale to the click at 120 in a session on it.
    private static func harborRoadRuns(_ journal: Journal) throws {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        _ = try practice(
            journal, sam, song: "Harbor Road", steps: [.init(kind: .song, minutes: 10)],
            tempos: [70, 84])
        let anas = try journal.startSession(
            for: ana, plannedMinutes: 20, songPath: "Harbor Road",
            steps: [.init(kind: .eyesClosed, minutes: 5), .init(kind: .scale, minutes: 5)],
            at: day)
        let (eyesClosed, scale) = (anas.orderedSteps[0], anas.orderedSteps[1])
        try journal.recordRep(clean: true, coldRun: false, tempoBPM: 76, in: eyesClosed, at: day)
        try journal.recordRep(
            clean: false, coldRun: false, tempoBPM: 90, in: eyesClosed, at: day + 1)
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: nil, in: eyesClosed, at: day + 2)
        try journal.recordRep(clean: true, coldRun: false, tempoBPM: 120, in: scale, at: day + 3)
        _ = try practice(
            journal, sam, song: "Morning Light",
            steps: [
                .init(
                    kind: .review, minutes: 5, title: "Harbor Road",
                    item: .song(path: "Harbor Road"))
            ],
            tempos: [88])
    }

    @Test func theBestCleanRunOnTheSongIsAnyonesFastestThatMoves() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        try Self.harborRoadRuns(journal)

        // Act
        let best = try journal.bestCleanTempo(ofSongAt: "Harbor Road", items: Self.harborRoad)

        // Assert: the review's 88; not the miss at 90 or the scale's 120
        #expect(best == 88)
    }

    @Test func aSongWithNoCleanRunsHasNoBestTempo() throws {
        // Arrange: only runs on another song
        let journal = try Journal(storage: .inMemory)
        try Self.harborRoadRuns(journal)

        // Act
        let best = try journal.bestCleanTempo(
            ofSongAt: "Paper Boats", items: ["song:Paper Boats"])

        // Assert
        #expect(best == nil)
    }

    @Test func aCorrectionMovesTheRunsWithATempoAndTheTempoGoals() throws {
        // Arrange: five runs with a tempo, a tempo goal, and a streak goal
        let journal = try Journal(storage: .inMemory)
        try Self.harborRoadRuns(journal)
        let lee = try journal.addPerson(named: "Lee", role: .student)
        for (text, kind, target) in [
            ("Harbor Road: 5 clean in a row at 92 BPM", Goal.Kind.tempo, 92),
            ("Harbor Road: 8 clean in a row", .streak, 8),
        ] {
            try journal.addGoal(
                text, kind: kind, target: target, item: "song:Harbor Road", source: .person,
                for: lee, on: Self.day)
        }

        // Act
        let moved = try journal.tempoValuesMoved(bySongAt: "Harbor Road", items: Self.harborRoad)

        // Assert: 70, 84, 76, 90 and 88, and the goal at 92
        #expect(moved == 6)
    }
}
