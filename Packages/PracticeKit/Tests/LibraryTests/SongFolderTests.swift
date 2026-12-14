import Foundation
import Library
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
}
