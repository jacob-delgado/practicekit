import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct HelpShownTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    private static func session(_ journal: Journal, _ person: Person) throws -> PracticeSession {
        try journal.startSession(
            for: person, plannedMinutes: 10, songPath: "Song", steps: [("song", 10)], at: noon)
    }

    @Test func eachTimeHelpAppearsItsReasonIsKeptWithTheSuggestionsTaken() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)

        // Act: three misses, one suggestion taken; then tense, nothing taken
        try journal.recordHelpShown("Three misses in a row", in: session, for: sam, at: Self.noon)
        try journal.recordHelpTaken("Slow down 10 BPM.", in: session, for: sam, at: Self.noon + 5)
        try journal.recordHelpShown("Feeling tense", in: session, for: sam, at: Self.noon + 60)

        // Assert
        #expect(
            try journal.help(in: session) == [
                HelpEpisode(reason: "Three misses in a row", taken: ["Slow down 10 BPM."]),
                HelpEpisode(reason: "Feeling tense", taken: []),
            ])
    }

    @Test func aVersionSevenJournalOpensAndRecordsWhyHelpAppeared() throws {
        // Arrange: a store written by version 7
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionEight-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV7.self)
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
        let session = try Self.session(journal, sam)
        try journal.recordHelpShown("Stuck", in: session, for: sam, at: Self.noon)

        // Assert
        #expect(try journal.help(in: session).map(\.reason) == ["Stuck"])
    }

    @Test(arguments: [
        (
            ["Slow down 10 BPM.", "Loop the hardest bars."],
            "Help: Three misses in a row. Tried: Slow down 10 BPM. Loop the hardest bars."
        ),
        ([], "Help: Three misses in a row. Nothing tried."),
    ])
    func helpSaysWhyItAppearedAndWhatWasTried(taken: [String], line: String) {
        // Arrange
        let episode = HelpEpisode(reason: "Three misses in a row", taken: taken)

        // Act
        let said = episode.line

        // Assert
        #expect(said == line)
    }

    @Test func aBackupFromBeforeHelpReasonsStillReads() throws {
        // Arrange: an archive's JSON without the field
        var json = try #require(
            try JSONSerialization.jsonObject(
                with: FileCoding.encoder.encode(JournalArchive())) as? [String: Any])
        json["helpShown"] = nil
        let data = try JSONSerialization.data(withJSONObject: json)

        // Act
        let archive = try FileCoding.decoder.decode(JournalArchive.self, from: data)

        // Assert
        #expect(archive.helpShown.isEmpty)
    }
}
