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

        // Assert
        #expect(due == .newShape(setAside: folder.beside(setAside)))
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
        #expect(due == .keptInLibrary(library))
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
        notices.shown(.keptInLibrary(library))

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
        #expect(first == .newShape(setAside: folder.beside(try #require(folder.asides().first))))
        #expect(second == .keptInLibrary(library))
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
        StartedFreshNotices(defaults: defaults, version: 1).shown(.keptInLibrary(library))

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
        StartedFreshNotices(defaults: defaults, version: 1).shown(.newShape(setAside: setAside))

        // Act
        let due = StartedFreshNotices(defaults: defaults, version: 2).due(
            journalFolder: folder.journal, library: library)

        // Assert
        #expect(due == .newShape(setAside: setAside))
    }

    /// The journal set aside last is known by when it was, not by its
    /// name: a second in the same second is named "… 2)", which sorts
    /// before the first.
    @Test func theJournalSetAsideLastIsSaid() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let library = folder.beside("Library")
        let first = folder.beside("Journal (earlier version, set aside 2026-12-16 18.06.00)")
        let second = folder.beside("Journal (earlier version, set aside 2026-12-16 18.06.00 2)")
        for (aside, minutesAgo) in [(first, 2.0), (second, 1.0)] {
            try FileManager.default.createDirectory(at: aside, withIntermediateDirectories: true)
            try FileManager.default.setAttributes(
                [.creationDate: Date.now.addingTimeInterval(-60 * minutesAgo)],
                ofItemAtPath: aside.path(percentEncoded: false))
        }

        // Act
        let due = try Self.notices().due(journalFolder: folder.journal, library: library)

        // Assert
        #expect(due == .newShape(setAside: second))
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
