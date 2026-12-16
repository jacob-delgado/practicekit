import Foundation
import Journal
import Testing

/// A journal set aside beside its folder, never deleted: by Start Over,
/// and as an open starts afresh after a change of shape. The
/// folder's name says how far a setting aside got, so a launch finishes
/// one a crash cut short.
@MainActor
struct SettingAsideTests {
    private static let now = Date(timeIntervalSince1970: 1_797_000_000)
    private static var stamp: String { TemporaryFolder.stamp(now) }

    @Test func startingNewSetsAsideAJournalThatWontOpen() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try OtherShape.writeStore(in: folder.journal)

        // Act
        let journal = try Journal.startingNew(in: folder.journal, now: Self.now)

        // Assert
        let aside = "Journal (set aside \(Self.stamp))"
        #expect(try folder.asides() == [aside])
        #expect(try OtherShape.tunes(in: folder.beside(aside)) == 1)
        #expect(try journal.people().isEmpty)
        #expect(folder.exists("journal.version"))
    }

    @Test func startingNewUsesAJournalThatOpensNow() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")

        // Act
        let journal = try Journal.startingNew(in: folder.journal, now: Self.now)

        // Assert
        #expect(try journal.people().map(\.name) == ["Sam"])
        #expect(try folder.asides().isEmpty)
    }

    @Test func aSetAsideOfTheSameSecondTakesTheNextNumber() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let earlier = folder.beside("Journal (set aside \(Self.stamp))")
        try FileManager.default.createDirectory(at: earlier, withIntermediateDirectories: true)
        try Data("kept".utf8).write(to: earlier.appending(path: "earlier"))
        try OtherShape.writeStore(in: folder.journal)

        // Act
        _ = try Journal.startingNew(in: folder.journal, now: Self.now)

        // Assert
        let second = "Journal (set aside \(Self.stamp) 2)"
        #expect(try Set(folder.asides()) == ["Journal (set aside \(Self.stamp))", second])
        #expect(try OtherShape.tunes(in: folder.beside(second)) == 1)
        #expect(
            FileManager.default.fileExists(
                atPath: earlier.appending(path: "earlier").path(percentEncoded: false)))
    }

    @Test func aRenameThatFailsChangesNothing() throws {
        // Arrange: a journal that won't open, in a folder that can't change
        let folder = try TemporaryFolder()
        try OtherShape.writeStore(in: folder.journal)
        try folder.setPermissions(0o555, of: folder.root)

        // Act & Assert
        #expect(throws: Journal.OpenFailure.unavailable(.noPermission)) {
            try Journal.startingNew(in: folder.journal, now: Self.now)
        }
        #expect(try folder.asides().isEmpty)
        #expect(try OtherShape.tunes(in: folder.journal) == 1)
    }

    @Test func aLaunchFinishesASetAsideWhoseNewJournalOpened() throws {
        // Arrange: set aside, and the new journal made, before a crash
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        try OtherShape.writeStore(in: folder.beside("Journal (setting aside \(Self.stamp))"))

        // Act
        let people = try Journal(storage: .folder(folder.journal)).people()

        // Assert
        #expect(try folder.asides() == ["Journal (set aside \(Self.stamp))"])
        #expect(people.map(\.name) == ["Sam"])
    }

    @Test(arguments: [false, true])
    func aLaunchPutsBackASetAsideWhoseNewJournalNeverOpened(withEmptyStore: Bool) throws {
        // Arrange: set aside, and the new folder begun, before a crash
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        let settingAside = folder.beside("Journal (earlier version, setting aside \(Self.stamp))")
        try FileManager.default.moveItem(at: folder.journal, to: settingAside)
        if withEmptyStore {
            try FileManager.default.createDirectory(
                at: folder.journal, withIntermediateDirectories: true)
            try Data().write(to: folder.file("journal.store"))
        }

        // Act
        let people = try Journal(storage: .folder(folder.journal)).people()

        // Assert
        #expect(try folder.asides().isEmpty)
        #expect(people.map(\.name) == ["Sam"])
    }

    @Test func aJournalOfAnEarlierVersionIsSetAsideAndANewOneOpens() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        let version = "version 0\nshape 0000\n"
        try Data(version.utf8).write(to: folder.file("journal.version"))

        // Act
        let journal = try Journal(storage: .folder(folder.journal), now: Self.now)

        // Assert
        let aside = "Journal (earlier version, set aside \(Self.stamp))"
        #expect(try folder.asides() == [aside])
        let asideVersion = folder.beside(aside).appending(path: "journal.version")
        #expect(try String(contentsOf: asideVersion, encoding: .utf8) == version)
        #expect(try journal.people().isEmpty)
        #expect(try folder.text(of: "journal.version") != version)
    }

    /// Of this version, another shape is set aside only when SwiftData
    /// can't read it as it is (`JournalOpeningTests` has one it reads).
    @Test func aJournalOfThisVersionThatWontReadAsItIsIsSetAsideAndANewOneOpens() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try OtherShape.writeStore(in: folder.journal)
        let version = "version \(Journal.schemaVersion)\nshape 0000\n"
        try Data(version.utf8).write(to: folder.file("journal.version"))

        // Act
        let journal = try Journal(storage: .folder(folder.journal), now: Self.now)

        // Assert
        let aside = "Journal (earlier version, set aside \(Self.stamp))"
        #expect(try folder.asides() == [aside])
        #expect(try OtherShape.tunes(in: folder.beside(aside)) == 1)
        #expect(try journal.people().isEmpty)
    }

    /// A launch puts a journal back only into a folder holding nothing
    /// but what an open began: anything else there leaves both as they
    /// are, so nothing is deleted that an open didn't make.
    @Test func aLaunchLeavesASetAsideAndAFolderHoldingAnythingElse() throws {
        // Arrange: set aside before a crash, and a stray file since in
        // the new folder, which has no version file
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        let settingAside = "Journal (setting aside \(Self.stamp))"
        try FileManager.default.moveItem(at: folder.journal, to: folder.beside(settingAside))
        try FileManager.default.createDirectory(
            at: folder.journal, withIntermediateDirectories: true)
        try Data("kept".utf8).write(to: folder.file("notes.txt"))

        // Act & Assert
        #expect(throws: Journal.OpenFailure.couldNotOpen) {
            try Journal(storage: .folder(folder.journal), now: Self.now)
        }
        #expect(try folder.text(of: "notes.txt") == "kept")
        #expect(try folder.asides() == [settingAside])
        #expect(
            FileManager.default.fileExists(
                atPath: folder.beside(settingAside).appending(path: "journal.store")
                    .path(percentEncoded: false)))
    }
}
