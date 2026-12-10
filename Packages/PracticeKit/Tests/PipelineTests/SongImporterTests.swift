import Foundation
import Library
import Pipeline
import Synchronization
import Testing

struct SongImporterTests {
    @Test func importingWritesStemsAndInfoWhereTheLibraryFindsThem() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Practice Song.wav")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())

        // Act
        let folder = try await importer.importSong(from: source)

        // Assert
        let songs = try LibraryScanner.songs(in: workspace.library)
        #expect(songs.map(\.name) == ["Practice Song"])
        #expect(songs.first?.isPlayable == true)
        #expect(songs.first?.folder.standardizedFileURL == folder.standardizedFileURL)
        #expect(songs.first?.info.tempoBPM != nil)
    }

    @Test func importingReportsEachStageInOrder() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let stages = Mutex<[ImportStage]>([])

        // Act
        _ = try await importer.importSong(from: source) { stage in
            stages.withLock { $0.append(stage) }
        }

        // Assert
        #expect(
            stages.withLock { $0 } == [
                .reading, .analyzing, .separating(0), .separating(0.5), .separating(1), .saving,
            ])
    }

    @Test func eachStemIsReportedAsItIsSaved() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let saved = Mutex<[Stem]>([])

        // Act
        _ = try await importer.importSong(
            from: source,
            stemSaved: { stem in
                saved.withLock { $0.append(stem) }
            })

        // Assert: every stem, in the library's order
        #expect(saved.withLock { $0 } == Stem.allCases)
    }

    @Test func theTempoIsFoundBeforeSeparationStarts() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let events = Mutex<[String]>([])

        // Act
        _ = try await importer.importSong(
            from: source,
            stage: { stage in
                if case .separating(0) = stage { events.withLock { $0.append("separating") } }
            },
            found: { info in
                events.withLock { $0.append(info.tempoBPM == nil ? "nothing" : "tempo") }
            })

        // Assert
        #expect(events.withLock { $0 } == ["tempo", "separating"])
    }

    @Test func aSongWithStemsIsAlreadyImported() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let before = importer.songInLibrary(from: source)

        // Act
        _ = try await importer.importSong(from: source)

        // Assert
        #expect(before == nil)
        #expect(importer.songInLibrary(from: source) == "Song")
    }

    @Test func anotherSongOfTheSameNameIsImportedBesideTheFirst() async throws {
        // Arrange: Song.wav imported, then another Song.wav a second longer
        let workspace = try Workspace()
        defer { workspace.remove() }
        let first = try workspace.writeSong(named: "Song.wav")
        let second = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 3)
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        _ = try await importer.importSong(from: first)

        // Act
        let wasImported = importer.songInLibrary(from: second)
        let folder = try await importer.importSong(from: second)

        // Assert: both kept, the first as it was
        #expect(wasImported == nil)
        #expect(folder.lastPathComponent == "Song 2")
        #expect(try LibraryScanner.songs(in: workspace.library).map(\.name) == ["Song", "Song 2"])
        #expect(importer.songInLibrary(from: first) == "Song")
        #expect(importer.songInLibrary(from: second) == "Song 2")
        #expect(importer.destination(for: first).lastPathComponent == "Song")
    }

    @Test func importingASongAgainKeepsTheTempoThePersonCorrected() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source)
        let corrected = SongInfo(tempoBPM: 77, isTempoConfirmed: true)
        try corrected.save(to: SongInfo.url(in: folder))

        // Act
        _ = try await importer.importSong(from: source)

        // Assert
        let info = SongInfo.load(from: SongInfo.url(in: folder))
        #expect(info.tempoBPM == 77)
        #expect(info.isTempoConfirmed)
    }

    @Test func aFileThatIsNotAudioIsUnreadable() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.url.appending(path: "notes.m4a")
        try Data("not audio".utf8).write(to: source)
        let separator = FakeSeparator()
        let importer = SongImporter(library: workspace.library, separator: separator)

        // Act & Assert
        await #expect(throws: SongImporter.Failure.unreadable) {
            _ = try await importer.importSong(from: source)
        }
        #expect(separator.callCount == 0)
    }

    @Test func aFailedSeparationLeavesNoSongBehind() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(
            library: workspace.library,
            separator: FakeSeparator(failing: CocoaError(.featureUnsupported)))

        // Act
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert
        #expect(try LibraryScanner.songs(in: workspace.library).isEmpty)
    }

    @Test func theSoundOfAVideoIsImported() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try await workspace.writeMovie(named: "Lesson.mov")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())

        // Act
        _ = try await importer.importSong(from: source)

        // Assert
        let songs = try LibraryScanner.songs(in: workspace.library)
        #expect(songs.map(\.name) == ["Lesson"])
        #expect(songs.first?.isPlayable == true)
    }

    @Test(arguments: ["Lesson.mov", "Clip.MP4", "Clip.m4v"])
    func videosAreRecognized(name: String) {
        // Arrange
        let file = URL(fileURLWithPath: "/tmp/\(name)")

        // Act
        let video = SongImporter.isVideo(file)

        // Assert
        #expect(video && SongImporter.canImport(file))
    }

    @Test(arguments: ["Song.m4a", "Song.MP3", "Song.wav", "Song.flac", "Song.aiff", "Song.aif"])
    func audioFilesCanBeImported(name: String) {
        // Arrange
        let file = URL(fileURLWithPath: "/tmp/\(name)")

        // Act
        let accepted = SongImporter.canImport(file)

        // Assert
        #expect(accepted)
    }

    @Test(arguments: ["Notes.txt", "Cover.jpg", "Song"])
    func otherFilesCannot(name: String) {
        // Arrange
        let file = URL(fileURLWithPath: "/tmp/\(name)")

        // Act
        let accepted = SongImporter.canImport(file)

        // Assert
        #expect(!accepted)
    }

    @Test func theSpaceASongWillTakeIsEstimatedFromItsLength() throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")

        // Act
        let bytes = try #require(SongImporter.estimatedStemBytes(for: source))

        // Assert: two seconds of four 24-bit stereo stems, FLAC at about 60%
        #expect(bytes == 1_270_080)
    }

    @Test func aFileThatIsNotAudioHasNoEstimate() throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.url.appending(path: "notes.m4a")
        try Data("not audio".utf8).write(to: source)

        // Act
        let bytes = SongImporter.estimatedStemBytes(for: source)

        // Assert
        #expect(bytes == nil)
    }
}

/// Importing a song of a name the library has: the same song is redone in
/// its folder, keeping what the person added; another goes beside it.
struct SongImporterAgainTests {
    @Test func aSongWhoseTracksCantBeMeasuredIsTheSameSongToRedo() async throws {
        // Arrange: Song imported, then its drums damaged
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source)
        let stems = try #require(StemFiles.find(in: folder.appending(path: "stems")))
        try Data("not audio".utf8).write(to: stems.url(for: .drums))

        // Act
        let song = importer.songInLibrary(from: source)
        let destination = importer.destination(for: source)

        // Assert: imported again, it repairs the song, not a copy beside it
        #expect(song == "Song")
        #expect(destination.lastPathComponent == "Song")
    }

    @Test func importingAgainKeepsTheTagsTheFileDoesntHave() async throws {
        // Arrange: Song imported from a tagged file
        let workspace = try Workspace()
        defer { workspace.remove() }
        let tagged = try await workspace.writeTaggedSong(
            named: "Song.m4a", title: "Harbor Road", artist: "The Tide", artwork: Data())
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let folder = try await importer.importSong(from: tagged)
        let untagged = try workspace.writeSong(named: "Song.wav", in: "Desktop")

        // Act
        _ = try await importer.importSong(from: untagged)

        // Assert: what the lyrics are found by stays
        let info = SongInfo.load(from: SongInfo.url(in: folder))
        #expect(info.title == "Harbor Road")
        #expect(info.artist == "The Tide")
    }

    @Test func aSongWhoseTracksWereDeletedKeepsItsFolderForItself() async throws {
        // Arrange: Song imported, then its tracks deleted to save space
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let longer = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source)
        try FileManager.default.removeItem(at: folder.appending(path: "stems"))

        // Act
        let another = importer.destination(for: longer)
        let same = importer.destination(for: source)

        // Assert: another song goes beside it; the same one brings it back
        #expect(another.lastPathComponent == "Song 2")
        #expect(same.lastPathComponent == "Song")
    }
}
