import Foundation
import Library
import Pipeline
import PracticeVocabulary

/// The Trash the app moves things to: a song, its separated tracks, and
/// what import and export put there rather than delete. The Mac's, where
/// Finder can put them back, or under UI test one in the test's library,
/// so no test run reaches the Mac's.
enum AppTrash {
    /// Moves an item to the Trash and returns where it went.
    static var moveItem: @Sendable (URL) throws -> URL {
        #if DEBUG
            if UITestLibrary.isActive { return UITestLibrary.trash }
        #endif
        return SongImporter.systemTrash
    }

    /// Whether an item is in the Trash ``moveItem`` moves to.
    static var holds: @Sendable (URL) -> Bool {
        #if DEBUG
            if UITestLibrary.isActive { return UITestLibrary.trashHolds }
        #endif
        return SongImporter.trashHolds
    }

    /// Where the Trash ``moveItem`` moves to holds the folders of songs
    /// of the library at `location`, by song, looked for away from the
    /// main actor: what a read of the library notes in the Trash as no
    /// move noted it (``Journal/songsListed(among:scanStartedAt:findingInTheTrashBy:lookingInTheTrashBy:)``).
    static func songFolders(
        of location: LibraryLocation
    ) -> @Sendable (Set<SongID>) async -> [SongID: SongFolderInTrash] {
        #if DEBUG
            if UITestLibrary.isActive { return UITestLibrary.songFoldersInTrash }
        #endif
        return location.songFoldersInTrash
    }

    /// Moves `item` to the Trash.
    static func move(_ item: URL) throws {
        _ = try moveItem(item)
    }

    /// Whether `folder`'s drive has a Trash ``moveItem`` can move to: a
    /// network or some external drives have none. Under UI test, the
    /// test's, unless the test asks for a drive without one.
    static func isThere(for folder: URL) async -> Bool {
        #if DEBUG
            if UITestLibrary.isActive { return !UITestLibrary.libraryHasNoTrash }
        #endif
        return await LibraryLocation(folder: folder).hasTrash()
    }
}
