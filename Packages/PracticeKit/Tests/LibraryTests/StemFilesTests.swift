import Audio
import Foundation
import Library
import Testing

struct StemFilesTests {
    @Test func flacStemsCarryTheGainStoredInHeadroomJSON() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song/stems", fileExtension: "flac")
        try folder.write(#"{"gain_db": -0.5}"#, at: "Song/stems/headroom.json")

        // Act
        let stems = StemFiles.find(in: folder.url.appending(path: "Song/stems"))

        // Assert
        let found = try #require(stems)
        #expect(found.storedGain == Decibels(-0.5))
        #expect(found.url(for: .drums).lastPathComponent == "drums.flac")
    }

    @Test func flacStemsWithoutHeadroomJSONWereStoredUnchanged() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song/stems", fileExtension: "flac")

        // Act
        let stems = StemFiles.find(in: folder.url.appending(path: "Song/stems"))

        // Assert
        #expect(try #require(stems).storedGain == Decibels(0))
    }

    /// The app writes FLAC alone, so stems of any other kind are none.
    @Test func wavStemsAreNotStems() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song/stems", fileExtension: "wav")

        // Act
        let stems = StemFiles.find(in: folder.url.appending(path: "Song/stems"))

        // Assert
        #expect(stems == nil)
    }

    @Test func aMissingStemMeansNoStems() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song/stems", fileExtension: "flac")
        try FileManager.default.removeItem(at: folder.url.appending(path: "Song/stems/other.flac"))

        // Act
        let stems = StemFiles.find(in: folder.url.appending(path: "Song/stems"))

        // Assert
        #expect(stems == nil)
    }
}
