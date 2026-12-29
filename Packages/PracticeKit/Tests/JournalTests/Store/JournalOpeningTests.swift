import Foundation
import Journal
import Testing

/// Opening the journal kept in a folder: the files checked before any is
/// read, its version file, and a read-only open before the store is
/// opened to save, so a store the journal can't read is left as it was.
@MainActor
struct JournalOpeningTests {
    /// The version file this build writes: its version, its shape, and the
    /// raw values it knows.
    private static var thisBuildsVersion: String {
        "version \(Journal.schemaVersion)\nshape \(Journal.shape.fingerprint)\n"
            + "values \(Journal.knownValuesFingerprint)\n"
    }

    @Test func aNewJournalWritesItsVersionBesideItsStore() throws {
        // Arrange
        let folder = try TemporaryFolder()

        // Act
        _ = try Journal(storage: .folder(folder.journal))

        // Assert
        #expect(try folder.text(of: "journal.version") == Self.thisBuildsVersion)
        #expect(folder.exists("journal.store"))
    }

    /// The values a version file names, another build's or none, are this
    /// build's once it has opened the journal, before it writes a row: a
    /// value it keeps is never under another build's.
    @Test(arguments: [TemporaryFolder.anotherBuildsValues, nil])
    func aJournalAnotherBuildKeptLastNamesThisBuildsValuesOnceOpened(values: String?) throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        try folder.writeVersion(knowing: values)

        // Act
        let journal = try Journal(storage: .folder(folder.journal))

        // Assert
        #expect(try folder.text(of: "journal.version") == Self.thisBuildsVersion)
        #expect(try journal.people().map(\.name) == ["Sam"])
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
        try OtherShape.writeStore(in: folder.journal)
        let newer = "version \(Journal.schemaVersion + 1)\nshape 0000\n"
        try Data(newer.utf8).write(to: folder.file("journal.version"))

        // Act & Assert: refused as newer, not as a store it couldn't open
        #expect(throws: Journal.OpenFailure.newer) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(try OtherShape.tunes(in: folder.journal) == 1)
        #expect(try folder.text(of: "journal.version") == newer)
        #expect(try folder.asides().isEmpty)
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
        #expect(try folder.text(of: "journal.version") == Self.thisBuildsVersion)
    }

    @Test(arguments: [
        "", "garbage", "version one\nshape 0000\n", "version 1\n", "shape 0000\n",
        "version 1\nshape 0000\nvalues \n", "version 1\nshape 0000\nshape 0000\n",
    ])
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
        #expect(try folder.asides().isEmpty)
    }

    /// Whatever values its version file names: they say what was kept,
    /// not the store's shape.
    @Test(arguments: [Journal.knownValuesFingerprint, TemporaryFolder.anotherBuildsValues, nil])
    func aStoreOfAnotherShapeIsRefusedUnchangedThoughItsVersionFileMatches(
        values: String?
    ) throws {
        // Arrange: a store of another shape, its version file the journal's
        let folder = try TemporaryFolder()
        try OtherShape.writeStore(in: folder.journal)
        try folder.writeVersion(knowing: values)

        // Act & Assert: refused, and still the store it was, not migrated
        #expect(throws: Journal.OpenFailure.couldNotOpen) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(try OtherShape.tunes(in: folder.journal) == 1)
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
