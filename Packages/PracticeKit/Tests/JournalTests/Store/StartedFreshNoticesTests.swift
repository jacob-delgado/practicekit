import Foundation
import Journal
import Testing

/// The notices that say the journal started afresh: after a change of
/// shape set an earlier journal aside, and for a library that keeps a
/// journal of its own, as builds before this one kept it. A change of
/// shape is due once per journal version, a library's journal once, until
/// shown.
@MainActor
struct StartedFreshNoticesTests {
    @Test func nothingIsDueForAJournalThatStartedHere() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let library = folder.beside("Library")
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        _ = try Journal(storage: .folder(folder.journal))

        // Act
        let due = try Self.notices().due(journalFolder: folder.journal, library: library)

        // Assert
        #expect(due == nil)
    }

    @Test func aJournalOfAnEarlierShapeSetAsideIsSaid() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let library = folder.beside("Library")
        try folder.keepJournal(holding: "Sam")
        try Data("version 0\nshape 0000\n".utf8).write(to: folder.file("journal.version"))
        _ = try Journal(storage: .folder(folder.journal))
        let setAside = try #require(folder.asides().first)

        // Act
        let due = try Self.notices().due(journalFolder: folder.journal, library: library)

        // Assert: said, of the journal set aside
        #expect(
            FileManager.default.fileExists(
                atPath: folder.beside(setAside).path(percentEncoded: false)))
        #expect(due == .newShape)
    }

    @Test func aLibraryKeepingAJournalOfItsOwnIsSaid() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let library = folder.beside("Library")
        let earlier = library.appending(path: ".practicekit", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: earlier, withIntermediateDirectories: true)
        try Data().write(to: earlier.appending(path: "journal.store"))
        _ = try Journal(storage: .folder(folder.journal))

        // Act
        let due = try Self.notices().due(journalFolder: folder.journal, library: library)

        // Assert
        #expect(due == .keptInLibrary)
    }

    @Test func aNoticeShownIsntDueAgain() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let library = folder.beside("Library")
        let earlier = library.appending(path: ".practicekit", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: earlier, withIntermediateDirectories: true)
        try Data().write(to: earlier.appending(path: "journal.store"))
        let notices = try Self.notices()

        // Act
        notices.shown(.keptInLibrary)

        // Assert
        #expect(notices.due(journalFolder: folder.journal, library: library) == nil)
    }

    @Test func bothAreSaidOneAfterTheOther() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let library = folder.beside("Library")
        let earlier = library.appending(path: ".practicekit", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: earlier, withIntermediateDirectories: true)
        try Data().write(to: earlier.appending(path: "journal.store"))
        try folder.keepJournal(holding: "Sam")
        try Data("version 0\nshape 0000\n".utf8).write(to: folder.file("journal.version"))
        _ = try Journal(storage: .folder(folder.journal))
        let notices = try Self.notices()

        // Act
        let first = notices.due(journalFolder: folder.journal, library: library)
        first.map(notices.shown)
        let second = notices.due(journalFolder: folder.journal, library: library)

        // Assert
        #expect(first == .newShape)
        #expect(second == .keptInLibrary)
    }

    /// A library keeps the journal builds before this one kept as long as
    /// the person keeps it, so its notice, once shown, is never due again,
    /// whatever version the journal comes to.
    @Test func theLibraryNoticeShownIsntDueAtALaterVersion() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let library = folder.beside("Library")
        let earlier = library.appending(path: ".practicekit", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: earlier, withIntermediateDirectories: true)
        try Data().write(to: earlier.appending(path: "journal.store"))
        let defaults = try Self.defaults()
        StartedFreshNotices(defaults: defaults, version: 1).shown(.keptInLibrary)

        // Act
        let due = StartedFreshNotices(defaults: defaults, version: 2).due(
            journalFolder: folder.journal, library: library)

        // Assert
        #expect(due == nil)
    }

    /// Each change of shape sets another journal aside, so its notice is
    /// due again at each version.
    @Test func aChangeOfShapeShownIsDueAgainAtALaterVersion() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let library = folder.beside("Library")
        let setAside = folder.beside("Journal (earlier version, set aside 2026-12-16 18.06.00)")
        try FileManager.default.createDirectory(at: setAside, withIntermediateDirectories: true)
        let defaults = try Self.defaults()
        StartedFreshNotices(defaults: defaults, version: 1).shown(.newShape)

        // Act
        let due = StartedFreshNotices(defaults: defaults, version: 2).due(
            journalFolder: folder.journal, library: library)

        // Assert
        #expect(due == .newShape)
    }

    /// Only whoever opened the app saw a notice: once shown, it stays to
    /// be read again (Help › What Started Again), a change of shape while
    /// the journal is at its version, a library's own journal ever.
    @Test func aNoticeShownStaysToBeReadAgain() throws {
        // Arrange
        let defaults = try Self.defaults()
        let notices = StartedFreshNotices(defaults: defaults, version: 1)
        let before = notices.shownNotices

        // Act
        notices.shown(.keptInLibrary)
        notices.shown(.newShape)

        // Assert: both, then only the library's at the next version
        #expect(before.isEmpty)
        #expect(notices.shownNotices == [.newShape, .keptInLibrary])
        let later = StartedFreshNotices(defaults: defaults, version: 2)
        #expect(later.shownNotices == [.keptInLibrary])
    }

    /// Notices with settings of their own.
    private static func notices() throws -> StartedFreshNotices {
        StartedFreshNotices(defaults: try defaults())
    }

    /// Settings of a test's own.
    private static func defaults() throws -> UserDefaults {
        let name = "StartedFreshNoticesTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }
}
