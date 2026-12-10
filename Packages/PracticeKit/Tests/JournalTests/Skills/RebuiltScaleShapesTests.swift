import Foundation
import Journal
import SwiftData
import Testing

/// The seven-note scales' numbered positions were rebuilt, each from three
/// notes a string into a pentatonic box with two notes more, keeping their
/// names: progress saved on the old shapes is for shapes the person never
/// played, so it is forgotten once, and a backup from before can't bring it
/// back.
@MainActor
struct RebuiltScaleShapesTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_000_000)
    private static let rebuilt = ["0-major-1", "9-naturalMinor-6"]
    private static let unchanged: Set<String> = ["0-major-open", "9-minorPentatonic-1"]
    private static let everyScale = rebuilt + unchanged.sorted()

    private static func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "RebuiltScaleShapesTests-\(UUID().uuidString)")
    }

    /// A store written by version 22, before the shapes were rebuilt, with
    /// Sam's progress on each of `scales`: a part passed, and a run from
    /// memory.
    private static func versionTwentyTwoStore(in folder: URL, with scales: [String]) throws -> URL {
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: JournalSchemaV22.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let sam = Person(name: "Sam", role: .student, color: "blue")
        container.mainContext.insert(sam)
        for scale in scales {
            let progress = ScaleProgress(personID: sam.id, scaleID: scale)
            progress.partsPassed = ["one"]
            container.mainContext.insert(progress)
            container.mainContext.insert(
                GatePartPass(personID: sam.id, scaleID: scale, part: "one", at: monday))
            container.mainContext.insert(
                ScaleColdRun(personID: sam.id, scaleID: scale, at: monday, clean: true))
        }
        try container.mainContext.save()
        return url
    }

    /// The scales with each kind of progress kept.
    private struct Kept: Equatable {
        var progress: Set<String>, passes: Set<String>, coldRuns: Set<String>

        /// Every kind of progress on `scales`.
        init(onEach scales: Set<String>) {
            progress = scales
            passes = scales
            coldRuns = scales
        }

        /// What `person` has kept in `journal`.
        @MainActor
        init(by person: Person, in journal: Journal) throws {
            progress = Set(try journal.scaleProgress(for: person).keys)
            passes = Set(try journal.gatePartPasses(for: person).map(\.scaleID))
            coldRuns = Set(try journal.scaleColdRuns(for: person).keys)
        }
    }

    @Test func aJournalFromBeforeForgetsTheProgressOnTheRebuiltShapes() throws {
        // Arrange
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try Self.versionTwentyTwoStore(in: folder, with: Self.everyScale)

        // Act
        let journal = try Journal(url: url)

        // Assert: the open position and the pentatonic's box stay
        let sam = try #require(try journal.people().first)
        #expect(try Kept(by: sam, in: journal) == Kept(onEach: Self.unchanged))
    }

    @Test func progressOnARebuiltShapeStaysWhenTheJournalOpensAgain() throws {
        // Arrange: a journal from before, opened once, then a part of the
        // new position 1 passed
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try Self.versionTwentyTwoStore(in: folder, with: [])
        do {
            let journal = try Journal(url: url)
            let sam = try #require(try journal.people().first)
            try journal.pass("one", of: "0-major-1", allParts: ["one"], for: sam, at: Self.monday)
        }

        // Act
        let journal = try Journal(url: url)

        // Assert
        let sam = try #require(try journal.people().first)
        #expect(try Kept(by: sam, in: journal).progress == ["0-major-1"])
    }

    /// A backup of Sam's progress on every scale, of `version`.
    private static func backup(ofVersion version: Int) throws -> JournalArchive {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for scale in everyScale {
            try journal.pass("one", of: scale, allParts: ["one"], for: sam, at: monday)
            try journal.recordColdRun(of: scale, clean: true, for: sam, at: monday + 86_400)
        }
        var archive = try journal.archive()
        archive.version = version
        return archive
    }

    @Test func aBackupFromBeforeRestoresWithoutTheProgressOnTheRebuiltShapes() throws {
        // Arrange
        let backup = try Self.backup(ofVersion: 1)
        let journal = try Journal(url: nil)

        // Act
        try journal.restore(backup)

        // Assert
        let sam = try #require(try journal.people().first)
        #expect(try Kept(by: sam, in: journal) == Kept(onEach: Self.unchanged))
    }

    @Test func aBackupMadeSinceKeepsTheProgressOnTheRebuiltShapes() throws {
        // Arrange
        let backup = try Self.backup(ofVersion: JournalArchive.currentVersion)
        let journal = try Journal(url: nil)

        // Act
        try journal.restore(backup)

        // Assert
        let sam = try #require(try journal.people().first)
        #expect(try Kept(by: sam, in: journal) == Kept(onEach: Set(Self.everyScale)))
    }
}
