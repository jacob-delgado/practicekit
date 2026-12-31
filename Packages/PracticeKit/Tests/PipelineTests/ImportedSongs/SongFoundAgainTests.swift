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
    /// and the tempo heard in them; with no mixes to name it, it has no
    /// name, and is told apart from others with none by its length.
    @Test func aSongsFolderIsFoundAgainInItsNewestTracks() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let folder = try await Self.importedFolder(in: workspace)
        let (olderID, older) = try #require(folder.completeStems.first)
        let newerID = UUID()
        try FileManager.default.copyItem(
            at: older.folder, to: SongFolder.stems(newerID, in: folder.folder))
        try FileManager.default.setAttributes(
            [.creationDate: Date.now - 3_600],
            ofItemAtPath: older.folder.path(percentEncoded: false))
        let scanned = try #require(try LibraryScanner.scan(in: workspace.library).folders.first)
        #expect(Set(scanned.completeStems.keys) == [olderID, newerID])

        // Act
        let found = try await SongFoundAgain.found(in: scanned)

        // Assert
        #expect(found.id == folder.id)
        #expect(found.title == "A song without a name (0:04)")
        #expect(found.stemsID == newerID)
        #expect(abs(found.recordingSeconds - 4) < 0.01)
        #expect(abs(try #require(found.foundTempoBPM) - 120) < 2)
    }

    /// A song added again plays as loud as it was imported: the gain its
    /// tracks were stored at, beneath the headroom a loud separation
    /// needs, is in their tags, which the scan reads, with no record of
    /// it anywhere else.
    @Test func aSongAddedAgainPlaysAtTheGainItWasImportedAt() async throws {
        // Arrange: imported from stems too loud for 24-bit FLAC, its
        // record then gone, as after a fresh start
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav", seconds: 4)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs,
            separator: FakeSeparator(scaledBy: 2))
        let imported = try await importer.importSong(from: source)
        let folder = try #require(try LibraryScanner.scan(in: workspace.library).folders.first)
        let afresh = KeptSongs()

        // Act: added again
        let found = try await SongFoundAgain.found(in: folder)
        try afresh.begin(found)
        try afresh.finish(found.id)

        // Assert
        let listed = try LibraryScanner.scan(in: workspace.library).songs(knowing: afresh.ready)
        let gain = try #require(imported.stems.storedGain)
        #expect(gain.value < -3)
        #expect(listed.first?.stems?.storedGain == gain)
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

    /// A tagged mix names its song, less what export added to its tags,
    /// and gives a song that had no album none.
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

        // Act
        let found = try await SongFoundAgain.found(in: folder)

        // Assert
        #expect(found.title == "Harbor Road")
        #expect(found.artist == "The Tide")
        #expect(found.album == nil)
    }

    /// A song renamed after its last tagged export comes back under its
    /// new title, from its newest mix's file name, keeping the artist and
    /// album its tagged mix gives: its mixes folder holds only its own.
    @Test func aSongRenamedSinceItsLastTaggedExportComesBackUnderItsNewTitle() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let folder = try await Self.importedFolder(in: workspace)
        try Self.writeMix(
            "Harbor Road - guitar only - 120 BPM.mp3", of: folder, madeSecondsAgo: 3_600,
            tags: MP3Encoder.Tags(
                title: "Harbor Road [guitar only] (120 BPM)", artist: "The Tide",
                album: "Low Water (Practice Tracks)"))
        try Self.writeMix("Harbor Lights - drums only.flac", of: folder, madeSecondsAgo: 60)

        // Act
        let found = try await SongFoundAgain.found(in: folder)

        // Assert
        #expect(found.title == "Harbor Lights")
        #expect(found.artist == "The Tide")
        #expect(found.album == "Low Water")
    }

    /// A song exported tagged, then untagged, never renamed, comes back
    /// under its tagged title exactly: its file's name holds the title
    /// made safe for a file, "/" and ":" as "-", and the tag holds it
    /// whole.
    @Test(arguments: [
        "AC/DC: Thunderstruck", ".38 Special", String(repeating: "Long ", count: 60) + "Road",
    ])
    func aTitleMadeSafeForAFileNameComesBackAsTagged(_ title: String) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let folder = try await Self.importedFolder(in: workspace)
        let variant = try #require(ExportVariant.all(transpose: Semitones(0), speeds: []).first)
        let tempo = SongTempo(confirmedBPM: 120)
        try Self.writeMix(
            variant.fileName(title: title, tempo: tempo, fileExtension: "mp3"), of: folder,
            madeSecondsAgo: 3_600,
            tags: MP3Encoder.Tags(title: variant.title(song: title, tempo: tempo)))
        try Self.writeMix(
            variant.fileName(title: title, tempo: tempo, fileExtension: "flac"), of: folder,
            madeSecondsAgo: 60)

        // Act
        let found = try await SongFoundAgain.found(in: folder)

        // Assert
        #expect(found.title == title)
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
