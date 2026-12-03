import Audio
import Library
import Testing

struct SongInfoTests {
    @Test func readsTempoAndTuningWrittenByThePythonScript() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.write(
            #"{"bpm": 123.0, "tuning": 0.17, "music_added": ["a.m4a"]}"#, at: "info.json")

        // Act
        let info = SongInfo.load(from: file)

        // Assert
        #expect(info.tempoBPM == 123.0)
        #expect(info.tuningOffset == Semitones(0.17))
    }

    @Test func aMissingFileMeansNothingIsKnownYet() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        // Act
        let info = SongInfo.load(from: folder.url.appending(path: "info.json"))

        // Assert
        #expect(info == SongInfo())
    }

    @Test func anUnreadableFileIsTreatedAsUnknownAndReanalyzed() throws {
        // Arrange: the script cached nothing it could not parse either
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = try folder.write("{not json", at: "info.json")

        // Act
        let info = SongInfo.load(from: file)

        // Assert
        #expect(info == SongInfo())
    }
}
