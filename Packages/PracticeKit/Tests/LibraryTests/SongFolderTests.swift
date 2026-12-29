import Foundation
import Library
import PracticeVocabulary
import Testing

struct SongFolderTests {
    @Test func earlierMixesGoBesideTheMixesUnderANameOfTheirOwn() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let song = folder.url.appending(path: "Harbor Road", directoryHint: .isDirectory)

        // Act
        let earlier = SongFolder.earlierMixes(in: song)

        // Assert: beside the mixes, never them
        #expect(earlier.deletingLastPathComponent() == song)
        #expect(earlier.lastPathComponent == "Earlier mixes")
        #expect(earlier != SongFolder.mixes(in: song))
    }

    @Test func earlierMixesNeverGoWhereEarlierOnesAre() throws {
        // Arrange: earlier mixes kept twice before
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write(at: "Harbor Road/Earlier mixes/Harbor Road.m4a")
        try folder.write(at: "Harbor Road/Earlier mixes 2/Harbor Road.m4a")
        let song = folder.url.appending(path: "Harbor Road", directoryHint: .isDirectory)

        // Act
        let earlier = SongFolder.earlierMixes(in: song)

        // Assert
        #expect(earlier.lastPathComponent == "Earlier mixes 3")
    }

    /// Only the names ``SongFolder/earlierMixes(in:)`` gives are earlier
    /// mixes: never a path, nor a number it never spells.
    @Test(arguments: [
        ("Earlier mixes", true), ("Earlier mixes 2", true), ("Earlier mixes 12", true),
        ("Earlier mixes 1", false), ("Earlier mixes 02", false), ("Earlier mixes ", false),
        ("Earlier mixes -2", false), ("../Earlier mixes", false), ("Earlier mixes 2/..", false),
        ("mixes", false),
    ])
    func onlyItsOwnNamesAreEarlierMixes(name: String, isEarlierMixes: Bool) {
        // Act & Assert
        #expect(SongFolder.isEarlierMixes(name) == isEarlierMixes)
    }

    /// A song's folder in the Trash is found by its name there, its
    /// song's ID, as the Trash keeps the name of what goes there; a song
    /// whose folder it doesn't hold isn't found.
    @Test func aSongsFolderInTheTrashIsFoundByItsName() throws {
        // Arrange
        let trash = try TemporaryFolder()
        defer { trash.remove() }
        let (held, elsewhere) = (SongID(), SongID())
        try trash.write(at: "\(held.folderName)/mixes/Harbor Road.m4a")

        // Act
        let found = SongFolder.folders(of: [held, elsewhere], inTrash: trash.url)

        // Assert
        #expect(
            found == [held: trash.url.appending(path: held.folderName, directoryHint: .isDirectory)]
        )
    }
}
