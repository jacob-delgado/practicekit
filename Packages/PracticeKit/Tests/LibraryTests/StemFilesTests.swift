import Audio
import Foundation
import Library
import Testing

struct StemFilesTests {
    @Test func flacStemsCarryTheGainTheirTagsKeep() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeTracks(in: "Song/stems", storedGain: Decibels(-0.5))

        // Act
        let stems = try StemFiles.find(in: folder.url.appending(path: "Song/stems"))

        // Assert
        let found = try #require(stems)
        #expect(found.storedGain == Decibels(-0.5))
        #expect(found.gainToUndo == Decibels(-0.5))
        #expect(found.url(for: .drums).lastPathComponent == "drums.flac")
    }

    /// Tracks written before PracticeKit kept their gain with them keep
    /// none, and play at the level they were stored at.
    @Test func untaggedStemsKeepNoGain() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeTracks(in: "Song/stems", storedGain: nil)

        // Act
        let stems = try StemFiles.find(in: folder.url.appending(path: "Song/stems"))

        // Assert
        let found = try #require(stems)
        #expect(found.storedGain == nil)
        #expect(found.gainToUndo == Decibels(0))
    }

    /// The tag is ReplayGain's style, its "dB" optional, under a name of
    /// PracticeKit's own: every library's stems keep it so.
    @Test(arguments: ["-2.250 dB", "-2.25", " -2.25dB "])
    func theGainIsReadWithOrWithoutItsUnit(value: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeTracks(in: "Song/stems", storedGain: nil)
        let stemsFolder = folder.url.appending(path: "Song/stems")
        try FLACComments.set(
            "PRACTICEKIT_STORED_GAIN", to: value, in: stemsFolder.appending(path: "drums.flac"))

        // Act
        let stems = try StemFiles.find(in: stemsFolder)

        // Assert
        #expect(try #require(stems).storedGain == Decibels(-2.25))
    }

    @Test func aGainTagThatIsntAGainIsAnError() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeTracks(in: "Song/stems", storedGain: nil)
        let stemsFolder = folder.url.appending(path: "Song/stems")
        try FLACComments.set(
            "PRACTICEKIT_STORED_GAIN", to: "loud", in: stemsFolder.appending(path: "drums.flac"))

        // Act & Assert
        #expect(throws: StemFiles.Failure.gainUnreadable("loud")) {
            try StemFiles.find(in: stemsFolder)
        }
    }

    @Test func drumsThatArentFLACAreAnError() throws {
        // Arrange: four empty files
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song/stems", fileExtension: "flac")

        // Act & Assert
        #expect(throws: FLACComments.Failure.notFLAC) {
            try StemFiles.find(in: folder.url.appending(path: "Song/stems"))
        }
    }

    /// The app writes FLAC alone, so stems of any other kind are none.
    @Test func wavStemsAreNotStems() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song/stems", fileExtension: "wav")

        // Act
        let stems = try StemFiles.find(in: folder.url.appending(path: "Song/stems"))

        // Assert
        #expect(stems == nil)
    }

    @Test func aMissingStemMeansNoStems() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeTracks(in: "Song/stems", storedGain: Decibels(0))
        try FileManager.default.removeItem(at: folder.url.appending(path: "Song/stems/other.flac"))

        // Act
        let stems = try StemFiles.find(in: folder.url.appending(path: "Song/stems"))

        // Assert
        #expect(stems == nil)
    }
}
