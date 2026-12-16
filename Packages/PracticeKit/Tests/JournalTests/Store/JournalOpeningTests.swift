import Foundation
import Journal
import SwiftData
import Testing

/// Opening the journal kept in a folder: the files checked before any is
/// read, its version file, and a read-only open before the store is
/// opened to save, so a store the journal can't read is left as it was.
@MainActor
struct JournalOpeningTests {
    @Test func aNewJournalWritesItsVersionBesideItsStore() throws {
        // Arrange
        let folder = try TemporaryFolder()

        // Act
        _ = try Journal(storage: .folder(folder.journal))

        // Assert
        #expect(
            try folder.text(of: "journal.version")
                == "version 1\nshape \(Journal.shape.fingerprint)\n")
        #expect(folder.exists("journal.store"))
    }

    @Test func aJournalOpensAgainWithWhatItKept() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam", as: .teacher)

        // Act: people live only as long as the journal holding them
        let reopened = try Journal(storage: .folder(folder.journal)).people()

        // Assert
        #expect(reopened.map(\.name) == ["Sam"])
        #expect(reopened.first?.role == .teacher)
    }

    @Test func aJournalWithoutItsVersionFileOpensAndGetsOne() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        try FileManager.default.removeItem(at: folder.file("journal.version"))

        // Act
        let people = try Journal(storage: .folder(folder.journal)).people()

        // Assert
        #expect(people.map(\.name) == ["Sam"])
        #expect(folder.exists("journal.version"))
    }

    @Test func aNewerJournalIsRefusedBeforeItsStoreIsOpened() throws {
        // Arrange: a store this build can't read, which a newer one wrote
        let folder = try TemporaryFolder()
        try Other.writeStore(in: folder)
        try Data("version 2\nshape 0000\n".utf8).write(to: folder.file("journal.version"))

        // Act & Assert: refused as newer, not as a store it couldn't open
        #expect(throws: Journal.OpenFailure.newer) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(try Other.tunes(in: folder) == 1)
        #expect(try folder.text(of: "journal.version") == "version 2\nshape 0000\n")
    }

    /// A newer journal is refused before anything of it is checked, so
    /// a log alone is never read as incomplete, nor an empty store taken
    /// for one a full disk left and removed.
    @Test(arguments: [
        ["journal.store-wal"], ["journal.store", "journal.store-wal", "journal.store-shm"],
    ])
    func aNewerJournalsFilesAreLeftAsTheyAre(files: [String]) throws {
        // Arrange: empty files a newer build left, beside its version file
        let folder = try TemporaryFolder()
        try FileManager.default.createDirectory(
            at: folder.journal, withIntermediateDirectories: true)
        for file in files { try Data().write(to: folder.file(file)) }
        let newer = "version \(Journal.schemaVersion + 1)\nshape 0000\n"
        try Data(newer.utf8).write(to: folder.file("journal.version"))

        // Act & Assert
        #expect(throws: Journal.OpenFailure.newer) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(files.filter { !folder.exists($0) } == [])
    }

    /// A journal of this version whose fingerprint differs, as when the
    /// Mac describes the same schema afresh, is opened when SwiftData reads
    /// its store as it is, and its version file is put right.
    @Test func aJournalOfThisVersionThatReadsAsItIsOpensThoughItsFingerprintDiffers() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        let written = "version \(Journal.schemaVersion)\nshape 0000\n"
        try Data(written.utf8).write(to: folder.file("journal.version"))

        // Act
        let people = try Journal(storage: .folder(folder.journal)).people()

        // Assert
        #expect(people.map(\.name) == ["Sam"])
        #expect(
            try folder.text(of: "journal.version")
                == "version \(Journal.schemaVersion)\nshape \(Journal.shape.fingerprint)\n")
    }

    /// A journal of this version whose fingerprint differs, and which
    /// SwiftData would have to migrate, is refused and left as it was.
    @Test func aJournalOfThisVersionThatWontReadAsItIsCouldNotOpen() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try Other.writeStore(in: folder)
        let written = "version \(Journal.schemaVersion)\nshape 0000\n"
        try Data(written.utf8).write(to: folder.file("journal.version"))

        // Act & Assert
        #expect(throws: Journal.OpenFailure.couldNotOpen) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(try Other.tunes(in: folder) == 1)
        #expect(try folder.text(of: "journal.version") == written)
    }

    @Test(arguments: ["", "garbage", "version one\nshape 0000\n", "version 1\n", "shape 0000\n"])
    func aVersionFileItCantReadCouldNotOpen(written: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        try Data(written.utf8).write(to: folder.file("journal.version"))

        // Act & Assert
        #expect(throws: Journal.OpenFailure.couldNotOpen) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(try folder.text(of: "journal.version") == written)
    }

    @Test func aStoreOfAnotherShapeIsRefusedUnchangedThoughItsVersionFileMatches() throws {
        // Arrange: a store of another shape, its version file the journal's
        let folder = try TemporaryFolder()
        try Other.writeStore(in: folder)
        let version = "version \(Journal.schemaVersion)\nshape \(Journal.shape.fingerprint)\n"
        try Data(version.utf8).write(to: folder.file("journal.version"))

        // Act & Assert: refused, and still the store it was, not migrated
        #expect(throws: Journal.OpenFailure.couldNotOpen) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(try Other.tunes(in: folder) == 1)
    }

    @Test(arguments: ["journal.store", "journal.store-wal", "journal.store-shm"])
    func aFolderWhereAStoreFileGoesIsInTheWay(name: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        try FileManager.default.createDirectory(
            at: folder.file(name), withIntermediateDirectories: true)

        // Act & Assert
        #expect(throws: Journal.OpenFailure.unavailable(.inTheWay(folder.file(name)))) {
            try Journal(storage: .folder(folder.journal))
        }
    }

    @Test func aFileWhereTheFolderGoesIsInTheWay() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let file = folder.root.appending(path: "Journal")
        try Data("a file".utf8).write(to: file)

        // Act & Assert
        #expect(throws: Journal.OpenFailure.unavailable(.inTheWay(file))) {
            try Journal(storage: .folder(folder.journal))
        }
    }

    @Test(arguments: ["journal.store-wal", "journal.store-shm"])
    func aLogWithoutItsStoreIsIncompleteAndKept(name: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        try FileManager.default.createDirectory(
            at: folder.journal, withIntermediateDirectories: true)
        try Data("the log".utf8).write(to: folder.file(name))

        // Act & Assert
        #expect(throws: Journal.OpenFailure.incomplete) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(folder.exists(name))
        #expect(!folder.exists("journal.store"))
    }

    @Test func anEmptyStoreWithALogIsIncomplete() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try FileManager.default.createDirectory(
            at: folder.journal, withIntermediateDirectories: true)
        try Data().write(to: folder.file("journal.store"))
        try Data("the log".utf8).write(to: folder.file("journal.store-wal"))

        // Act & Assert
        #expect(throws: Journal.OpenFailure.incomplete) {
            try Journal(storage: .folder(folder.journal))
        }
    }

    @Test func anEmptyStoreAloneIsMadeAfresh() throws {
        // Arrange: what a create that failed on a full disk leaves
        let folder = try TemporaryFolder()
        try FileManager.default.createDirectory(
            at: folder.journal, withIntermediateDirectories: true)
        try Data().write(to: folder.file("journal.store"))

        // Act
        let journal = try Journal(storage: .folder(folder.journal))
        try journal.addPerson(named: "Sam", role: .student)

        // Assert
        #expect(try journal.people().map(\.name) == ["Sam"])
    }

    @Test func aFolderItCantWriteIsNoPermission() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try FileManager.default.createDirectory(
            at: folder.journal, withIntermediateDirectories: true)
        try folder.setPermissions(0o555, of: folder.journal)

        // Act & Assert
        #expect(throws: Journal.OpenFailure.unavailable(.noPermission)) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(Journal.whyUnavailable(in: folder.journal) == .noPermission)
    }

    @Test func aStoreItCantReadIsNoPermission() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        try folder.setPermissions(0o000, of: folder.file("journal.store"))

        // Act & Assert
        #expect(throws: Journal.OpenFailure.unavailable(.noPermission)) {
            try Journal(storage: .folder(folder.journal))
        }
    }

    @Test func aFolderItCanUseHasNothingInTheWay() throws {
        // Arrange
        let folder = try TemporaryFolder()

        // Act
        _ = try Journal(storage: .folder(folder.journal))

        // Assert
        #expect(Journal.whyUnavailable(in: folder.journal) == nil)
    }
}

/// A store of another shape than the journal's, holding one tune.
private enum Other {
    @Model final class Tune {
        var title = ""
        init() {}
    }

    private static let schema = Schema([Tune.self])

    static func writeStore(in folder: TemporaryFolder) throws {
        try FileManager.default.createDirectory(
            at: folder.journal, withIntermediateDirectories: true)
        let context = ModelContext(try container(in: folder, allowsSave: true))
        context.insert(Tune())
        try context.save()
    }

    /// How many tunes the store holds, read as this shape, read-only: a
    /// store migrated to the journal's shape would hold none, or fail.
    static func tunes(in folder: TemporaryFolder) throws -> Int {
        try ModelContext(try container(in: folder, allowsSave: false)).fetchCount(
            FetchDescriptor<Tune>())
    }

    private static func container(
        in folder: TemporaryFolder, allowsSave: Bool
    ) throws
        -> ModelContainer
    {
        try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(
                schema: schema, url: folder.file("journal.store"), allowsSave: allowsSave,
                cloudKitDatabase: .none))
    }
}
