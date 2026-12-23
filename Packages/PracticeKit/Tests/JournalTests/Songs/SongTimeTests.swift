import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// The player's read of a person's time with a song, a slice at a time.
@MainActor
struct SongTimeTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)
    private static let canPlay = start + 5_000

    @Test func aPersonsTimeWithASongIsTheirFinishedSessionsAndPlaysOfItAlone() async throws {
        // Arrange: Sam's sessions and plays of Song A before Can Play and
        // after it, beside his running session, his sessions and plays of
        // nothing or Song B, and Alex's of Song A
        let (journal, sam) = try Self.histories()
        var turnsEnded = 0

        // Act
        let time = try await journal.time(on: songA, for: sam, between: { turnsEnded += 1 })

        // Assert: 600 + 300 s of sessions and a counted 90 s play are
        // practice; 120 + 60 s of plays are playing; after Can Play came
        // a session and two plays
        #expect(time.practiceSeconds == 990)
        #expect(time.playingSeconds == 180)
        #expect(time.revisits == 3)
        #expect(time.canPlaySince == Self.canPlay)
        #expect(turnsEnded == 1)
    }

    @Test func aLongHistoryIsReadASliceAtATimeWithTheAppFreeBetween() async throws {
        // Arrange: more sessions and plays than a slice holds, the plays
        // all begun at one moment, past a slice's end
        let journal = try Journal.uncheckedInMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for index in 0..<301 {
            let began = Self.start + Double(index) * 100
            let session = try journal.startSession(
                for: sam, song: songA, steps: [(.song, 10)], at: began)
            try journal.finish(session, at: began + 60, pausedSeconds: 0)
        }
        for _ in 0..<1_001 {
            try journal.recordPlay(of: songA, for: sam, from: Self.start + 40_000, seconds: 2)
        }
        var turnsEnded = 0

        // Act
        let time = try await journal.time(on: songA, for: sam, between: { turnsEnded += 1 })

        // Assert: every one once; the turn ended after each full slice
        // and between the sessions and the plays
        #expect(time.practiceSeconds == 301 * 60)
        #expect(time.playingSeconds == 1_001 * 2)
        #expect(turnsEnded == 3)
    }

    /// The turn of the read a play is kept in: once the sessions are read,
    /// or between two slices of plays.
    @Test(arguments: [1, 2])
    func aPlayKeptWhileTheReadRunsIsInItsResultOnce(keptInTurn turn: Int) async throws {
        // Arrange: a full slice of Sam's 2 s plays of Song A, and a pause
        // landing in the read's turn `turn`: the 90 s play from 30,000 s
        let journal = try Journal.uncheckedInMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for index in 0..<1_000 {
            try journal.recordPlay(
                of: songA, for: sam, from: Self.start + Double(index) * 10, seconds: 2)
        }
        var turnsEnded = 0

        // Act
        let time = try await journal.time(
            on: songA, for: sam,
            between: {
                turnsEnded += 1
                guard turnsEnded == turn else { return }
                try journal.recordPlay(of: songA, for: sam, from: Self.start + 30_000, seconds: 90)
            })

        // Assert: every play once, the one kept meanwhile too
        #expect(time.playingSeconds == 1_000 * 2 + 90)
        #expect(turnsEnded == 2)
    }

    @Test func aRemovalBetweenSlicesEndsTheReadBeforeDeletingAnything() async throws {
        // Arrange
        let (journal, sam) = try Self.histories()
        var removal: Task<Void, any Error>?

        // Act: Sam's removal begins once his sessions are read
        await #expect(throws: CancellationError.self) {
            _ = try await journal.time(
                on: songA, for: sam,
                between: {
                    try journal.beginRemoving(sam)
                    removal = Task { try await journal.continueRemoval() }
                })
        }
        try await removal?.value

        // Assert: the read ended, then the removal went through
        #expect(removal != nil)
        #expect(try journal.people().map(\.name) == ["Alex"])
        #expect(try journal.rowCounts()["PracticeSession"] == 1)
        #expect(try journal.rowCounts()["PlayTime"] == 1)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aSongWithNoTimeHasNone() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.recordPlay(of: songB, for: sam, from: Self.start, seconds: 60)

        // Act
        let time = try await journal.time(on: songA, for: sam)

        // Assert
        #expect(time.practiceSeconds == 0)
        #expect(time.playingSeconds == 0)
        #expect(time.revisits == 0)
        #expect(time.canPlaySince == nil)
    }

    /// Sam's time with Song A, before Can Play and after, beside
    /// everything a read of it leaves out; and Alex's.
    private static func histories() throws -> (journal: Journal, sam: Person) {
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let sitting = { (person: Person, song: SongID?, began: Double, seconds: Double) in
            let session = try journal.startSession(
                for: person, song: song, steps: [(.song, 10)], at: start + began)
            try journal.finish(session, at: start + began + seconds, pausedSeconds: 0)
        }
        try sitting(sam, songA, 0, 600)
        try journal.recordPlay(of: songA, for: sam, from: start + 1_000, seconds: 120)
        try sitting(sam, nil, 2_000, 400)
        try sitting(sam, songB, 3_000, 500)
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: canPlay)
        try sitting(sam, songA, 6_000, 300)
        let counted = try #require(
            try journal.recordPlay(of: songA, for: sam, from: start + 7_000, seconds: 90))
        try journal.countAsPractice(counted)
        try journal.recordPlay(of: songA, for: sam, from: start + 8_000, seconds: 60)
        try journal.recordPlay(of: nil, for: sam, from: start + 9_000, seconds: 70)
        try journal.recordPlay(of: songB, for: sam, from: start + 9_500, seconds: 80)
        try sitting(alex, songA, 10_000, 1_000)
        try journal.recordPlay(of: songA, for: alex, from: start + 12_000, seconds: 500)
        _ = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)], at: start + 20_000)
        return (journal, sam)
    }
}
