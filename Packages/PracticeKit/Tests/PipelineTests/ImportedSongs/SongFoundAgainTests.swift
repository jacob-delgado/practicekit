import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// What Add Again finds in a song's folder whose journal record is gone:
/// its newest whole tracks, measured and heard again, and its name from
/// its mixes.
@MainActor
struct SongFoundAgainTests {
    /// The folder of a song imported from four seconds of a click at 120
    /// BPM, as a scan finds it once its record is gone.
    private static func importedFolder(in workspace: Workspace) async throws -> SongFolderFound {
        let source = try workspace.writeSong(named: "Song.wav", seconds: 4)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        _ = try await importer.importSong(from: source)
        return try #require(try LibraryScanner.scan(in: workspace.library).folders.first)
    }

    /// Writes half a second of a tone as the mix `name` of the song in
    /// `folder`, made `age` seconds ago, tagged with `tags` if an MP3.
    private static func writeMix(
        _ name: String, of folder: SongFolderFound, madeSecondsAgo age: Double,
        tags: MP3Encoder.Tags = MP3Encoder.Tags()
    ) throws {
        let mixes = SongFolder.mixes(in: folder.folder)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        let file = mixes.appending(path: name)
        let tone = (0..<22_050).map { Float(0.2 * sin(Double($0) * 2 * .pi * 220 / 44_100)) }
        let audio = AudioSamples(channels: [tone, tone], sampleRate: 44_100)
        if file.pathExtension == "mp3" {
            try MP3Encoder.write(audio, to: file, tags: tags)
        } else {
            try AudioFile.write(audio, to: file, as: .flac)
        }
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now - age], ofItemAtPath: file.path(percentEncoded: false))
    }

    /// A song is found again in its newest whole tracks, at their length
    /// and the tempo heard in them, at no gain, as theirs can't be known;
    /// with no mixes to name it, it has no name, and is told apart from
    /// others with none by its length.
    @Test func aSongsFolderIsFoundAgainInItsNewestTracks() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let folder = try await Self.importedFolder(in: workspace)
        let (olderID, older) = try #require(folder.completeStems.first)
        let newerID = UUID()
        try FileManager.default.copyItem(
            at: older, to: SongFolder.stems(newerID, in: folder.folder))
        try FileManager.default.setAttributes(
            [.creationDate: Date.now - 3_600], ofItemAtPath: older.path(percentEncoded: false))
        let scanned = try #require(try LibraryScanner.scan(in: workspace.library).folders.first)
        #expect(Set(scanned.completeStems.keys) == [olderID, newerID])

        // Act
        let found = try await SongFoundAgain.found(in: scanned)

        // Assert
        #expect(found.id == folder.id)
        #expect(found.title == "A song without a name (0:04)")
        #expect(found.stemsID == newerID)
        #expect(found.stemsGainDB == 0)
        #expect(abs(found.recordingSeconds - 4) < 0.01)
        #expect(abs(try #require(found.foundTempoBPM) - 120) < 2)
    }

    /// With no tagged mix, the newest mix names its song by its file's
    /// name, which carries no artist or album.
    @Test func aFLACMixNamesItsSongFromItsFileName() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let folder = try await Self.importedFolder(in: workspace)
        try Self.writeMix("Old Demo - drums only.flac", of: folder, madeSecondsAgo: 7_200)
        try Self.writeMix(
            "Harbor Road - guitar only - 90 BPM.flac", of: folder, madeSecondsAgo: 3_600)

        // Act
        let found = try await SongFoundAgain.found(in: folder)

        // Assert
        #expect(found.title == "Harbor Road")
        #expect(found.artist == nil)
        #expect(found.album == nil)
    }

    /// A tagged mix names its song before any newer untagged one, less
    /// what export added to its tags, and gives a song that had no album
    /// none.
    @Test func anMP3MixWithNoAlbumGivesNoAlbum() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let folder = try await Self.importedFolder(in: workspace)
        try Self.writeMix(
            "Harbor Road - guitar only - 120 BPM.mp3", of: folder, madeSecondsAgo: 3_600,
            tags: MP3Encoder.Tags(
                title: "Harbor Road [guitar only] (120 BPM)", artist: "The Tide",
                album: "Practice (Practice Tracks)"))
        try Self.writeMix("Night Drive - drums only.flac", of: folder, madeSecondsAgo: 60)

        // Act
        let found = try await SongFoundAgain.found(in: folder)

        // Assert
        #expect(found.title == "Harbor Road")
        #expect(found.artist == "The Tide")
        #expect(found.album == nil)
    }

    /// A folder whose tracks aren't whole can't be found again.
    @Test func aFolderWithoutWholeTracksIsntFoundAgain() async throws {
        // Arrange
        let folder = SongFolderFound(
            id: SongID(), folder: FileManager.default.temporaryDirectory)

        // Act & Assert
        await #expect(throws: SongFoundAgain.Failure.noTracks) {
            try await SongFoundAgain.found(in: folder)
        }
    }
}
