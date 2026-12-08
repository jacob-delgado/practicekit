import Foundation
import Journal
import SwiftData
import Testing

/// A rep played with the guitar turned off, so the person played its
/// part: the last step before a song is ready is a clean cold run at full
/// speed that way.
@MainActor
struct GuitarOffTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400

    /// A finished session on `song` on day `day` from noon, its one step
    /// `step`: its cold run at `bpm`, clean unless `missed`, with the
    /// guitar `guitar`, then a warm clean rep at `warmBPM` with the guitar
    /// silent, if given.
    private static func play(
        _ song: String, coldRunAt bpm: Int, missed: Bool = false,
        guitar: GuitarPart = .silent, warmBPM: Int? = nil,
        step plan: SessionStep.Plan = .init(kind: "song", minutes: 10), day: Int,
        by person: Person, in journal: Journal
    ) throws {
        let date = noon + Double(day) * Self.day
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, songPath: song, steps: [plan], at: date)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: !missed, coldRun: true, tempoBPM: bpm, guitar: guitar, in: step, at: date + 30)
        if let warmBPM {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: warmBPM, guitar: .silent, in: step,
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
        try Self.play("Song A", coldRunAt: 130, guitar: .heard, day: 3, by: sam, in: journal)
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
        try Self.play("Song A", coldRunAt: 100, guitar: .heard, day: 0, by: sam, in: journal)

        // Act & Assert
        #expect(try journal.fastestCleanColdRunWithGuitarOff(ofSong: "Song A", for: sam) == nil)
    }

    @Test func aPartsColdRunOrAnotherStepsIsNotTheSongs() throws {
        // Arrange: the whole song at 100; its chorus alone at 120; a scale
        // step in a session on it at 130
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play("Song A", coldRunAt: 100, day: 0, by: sam, in: journal)
        try Self.play(
            "Song A", coldRunAt: 120,
            step: .init(kind: "song", minutes: 10, title: "Song A, Chorus", item: "chorus"),
            day: 1, by: sam, in: journal)
        try Self.play(
            "Song A", coldRunAt: 130, step: .init(kind: "scale", minutes: 10), day: 2, by: sam,
            in: journal)

        // Act
        let fastest = try journal.fastestCleanColdRunWithGuitarOff(ofSong: "Song A", for: sam)

        // Assert: the whole song's alone
        #expect(fastest == 100)
    }

    @Test func eachPersonFindsTheirOwn() throws {
        // Arrange: Ana at 100, Sam at 110, on the same song
        let journal = try Journal(url: nil)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play("Song A", coldRunAt: 100, day: 0, by: ana, in: journal)
        try Self.play("Song A", coldRunAt: 110, day: 0, by: sam, in: journal)

        // Act
        let anas = try journal.fastestCleanColdRunWithGuitarOff(ofSong: "Song A", for: ana)
        let sams = try journal.fastestCleanColdRunWithGuitarOff(ofSong: "Song A", for: sam)

        // Assert
        #expect(anas == 100 && sams == 110)
    }

    @Test func aVersionSeventeenJournalOpensAndKeepsTheGuitarOff() throws {
        // Arrange: a store written by version 17
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionSeventeen-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV17.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(Person(name: "Sam", role: .student, color: "blue"))
            try container.mainContext.save()
        }

        // Act
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        try Self.play("Song A", coldRunAt: 100, day: 0, by: sam, in: journal)

        // Assert
        #expect(try journal.fastestCleanColdRunWithGuitarOff(ofSong: "Song A", for: sam) == 100)
    }

    @Test func removingAPersonRemovesTheirGuitarOffReps() throws {
        // Arrange: Ana's and Sam's cold runs with the guitar off
        let journal = try Journal(url: nil)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play("Song A", coldRunAt: 100, day: 0, by: ana, in: journal)
        try Self.play("Song A", coldRunAt: 110, day: 0, by: sam, in: journal)

        // Act
        try journal.remove(sam)

        // Assert: Ana's alone are left
        #expect(try journal.archive().guitarOffReps.count == 1)
        #expect(try journal.fastestCleanColdRunWithGuitarOff(ofSong: "Song A", for: ana) == 100)
    }
}
