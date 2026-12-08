import Foundation
import Journal
import Testing

/// A rep played with the guitar turned off, so the person played its
/// part: the last step before a song is ready is a clean cold run at full
/// speed that way.
@MainActor
struct GuitarOffTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400

    /// A session on `song` on day `day` from noon: its cold run at `bpm`,
    /// clean unless `missed`, with the guitar off when `guitarOff`, then
    /// a warm clean rep at `warmBPM` with the guitar off, if given.
    private static func play(
        _ song: String, coldRunAt bpm: Int, missed: Bool = false, guitarOff: Bool = true,
        warmBPM: Int? = nil, day: Int, by person: Person, in journal: Journal
    ) throws {
        let date = noon + Double(day) * Self.day
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, songPath: song, steps: [("song", 10)], at: date)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: !missed, coldRun: true, tempoBPM: bpm, guitarOff: guitarOff, in: step,
            at: date + 30)
        if let warmBPM {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: warmBPM, guitarOff: true, in: step,
                at: date + 60)
        }
        try journal.finish(session, at: date + 600, pausedSeconds: 0)
    }

    @Test func theFastestCleanColdRunWithTheGuitarOffIsFound() throws {
        // Arrange: on Song A, clean with the guitar off at 100 then 110; a
        // missed one at 120; clean with it on at 130; a warm rep at 140;
        // and Song B at 150
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play("Song A", coldRunAt: 100, day: 0, by: sam, in: journal)
        try Self.play("Song A", coldRunAt: 110, day: 1, by: sam, in: journal)
        try Self.play("Song A", coldRunAt: 120, missed: true, day: 2, by: sam, in: journal)
        try Self.play("Song A", coldRunAt: 130, guitarOff: false, day: 3, by: sam, in: journal)
        try Self.play(
            "Song A", coldRunAt: 90, warmBPM: 140, day: 4, by: sam, in: journal)
        try Self.play("Song B", coldRunAt: 150, day: 5, by: sam, in: journal)

        // Act
        let fastest = try journal.fastestCleanColdRunWithGuitarOff(ofSong: "Song A", for: sam)

        // Assert
        #expect(fastest == 110)
    }

    @Test func cleanColdRunsWithTheGuitarOnFindNone() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play("Song A", coldRunAt: 100, guitarOff: false, day: 0, by: sam, in: journal)

        // Act & Assert
        #expect(try journal.fastestCleanColdRunWithGuitarOff(ofSong: "Song A", for: sam) == nil)
    }

    @Test func removingAPersonRemovesTheirGuitarOffReps() throws {
        // Arrange: Ana's and Sam's cold runs with the guitar off
        let journal = try Journal(url: nil)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play("Song A", coldRunAt: 100, day: 0, by: ana, in: journal)
        try Self.play("Song A", coldRunAt: 100, day: 0, by: sam, in: journal)

        // Act
        try journal.remove(sam)

        // Assert: Ana's alone are left
        #expect(try journal.archive().guitarOffReps.count == 1)
        #expect(try journal.fastestCleanColdRunWithGuitarOff(ofSong: "Song A", for: ana) == 100)
    }
}
