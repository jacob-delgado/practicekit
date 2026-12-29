import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Synchronization
import Testing

@MainActor
struct SongImporterTests {
    @Test func importingWritesStemsAndInfoWhereTheLibraryFindsThem() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Practice Song.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())

        // Act
        let folder = try await importer.importSong(from: source).folder

        // Assert: in the library's songs, in a folder named for its ID
        let songs = try workspace.listed()
        #expect(songs.map(\.name) == ["Practice Song"])
        #expect(songs.first?.isPlayable == true)
        #expect(songs.first?.folder.standardizedFileURL == folder.standardizedFileURL)
        #expect(songs.first?.id.folderName == folder.lastPathComponent)
        #expect(songs.first?.tempo.foundBPM != nil)
    }

    @Test func aSongIsTitledByItsFilesTitleTag() async throws {
        // Arrange: a file named for its place on an album
        let workspace = try Workspace()
        defer { workspace.remove() }
        let tagged = try await workspace.writeTaggedSong(
            named: "01 Track.m4a", title: "Harbor Road", artist: "The Tide", artwork: Data())
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())

        // Act
        _ = try await importer.importSong(from: tagged)

        // Assert
        #expect(try workspace.listed().map(\.name) == ["Harbor Road"])
        #expect(importer.songInLibrary(from: tagged) == "Harbor Road")
    }

    @Test func importingReportsEachStageInOrder() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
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
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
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
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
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
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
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
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        _ = try await importer.importSong(from: first)

        // Act
        let wasImported = importer.songInLibrary(from: second)
        let saved = try await importer.importSong(from: second)

        // Assert: both kept, the first as it was
        #expect(wasImported == nil)
        #expect(saved.title == "Song 2")
        #expect(try workspace.listed().map(\.name) == ["Song", "Song 2"])
        #expect(importer.songInLibrary(from: first) == "Song")
        #expect(importer.songInLibrary(from: second) == "Song 2")
    }

    @Test func importingAgainReplacesTheTracksInTheSongsOwnFolder() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source).folder
        let before = SongFolder.stemsFolders(in: folder)

        // Act
        let again = try await importer.importSong(from: source).folder

        // Assert: one set of tracks, the new
        let after = SongFolder.stemsFolders(in: folder)
        #expect(again.standardizedFileURL == folder.standardizedFileURL)
        #expect(before.count == 1)
        #expect(after.count == 1)
        #expect(after.map(\.lastPathComponent) != before.map(\.lastPathComponent))
        #expect(try workspace.listed().map(\.name) == ["Song"])
    }

    /// The journal keeps a tempo the person confirmed apart from the one
    /// found, so an import again hands it the tempo found anew.
    @Test func importingASongAgainFindsItsTempoAnew() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        _ = try await importer.importSong(from: source)

        // Act
        let saved = try await importer.importSong(from: source)

        // Assert
        #expect(workspace.facts(of: saved)?.tempo.foundBPM != nil)
    }

    @Test func aFileThatIsNotAudioIsUnreadable() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.url.appending(path: "notes.m4a")
        try Data("not audio".utf8).write(to: source)
        let separator = FakeSeparator()
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: separator)

        // Act & Assert
        await #expect(throws: SongImporter.Failure.unreadable) {
            _ = try await importer.importSong(from: source)
        }
        #expect(separator.callCount == 0)
    }

    @Test func aFileThatIsGoneIsMissingNotUnreadable() async throws {
        // Arrange: as a song on a disk ejected after it was queued
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.url.appending(path: "Gone.m4a")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())

        // Act & Assert
        await #expect(throws: SongImporter.Failure.missing) {
            _ = try await importer.importSong(from: source)
        }
    }

    @Test func aFailedSeparationLeavesNoSongBehind() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs,
            separator: FakeSeparator(failing: CocoaError(.featureUnsupported)))

        // Act
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert
        #expect(try workspace.listed().isEmpty)
    }

    @Test func theSoundOfAVideoIsImported() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try await workspace.writeMovie(named: "Lesson.mov")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())

        // Act
        _ = try await importer.importSong(from: source)

        // Assert
        let songs = try workspace.listed()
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
@MainActor
struct SongImporterAgainTests {
    @Test func aSongWhoseTracksCantBeMeasuredIsTheSameSongToRedo() async throws {
        // Arrange: Song imported, then its drums damaged
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source).folder
        try Self.damageTheDrums(of: folder)

        // Act
        let song = importer.songInLibrary(from: source)
        let again = try await importer.importSong(from: source).folder

        // Assert: imported again, it repairs the song, not a copy beside it
        #expect(song == "Song")
        #expect(again.standardizedFileURL == folder.standardizedFileURL)
    }

    /// Writes over the drums of the song in `folder`, so its tracks can't
    /// be measured.
    static func damageTheDrums(of folder: URL) throws {
        let stems = try #require(SongFolder.stemsFolders(in: folder).first)
        try Data("not audio".utf8).write(to: stems.appending(path: "\(Stem.drums.rawValue).flac"))
    }

    @Test func importingAgainKeepsTheTagsTheFileDoesntHave() async throws {
        // Arrange: Harbor Road imported from a tagged file
        let workspace = try Workspace()
        defer { workspace.remove() }
        let tagged = try await workspace.writeTaggedSong(
            named: "Song.m4a", title: "Harbor Road", artist: "The Tide", artwork: Data())
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        _ = try await importer.importSong(from: tagged)
        let untagged = try workspace.writeSong(named: "Harbor Road.wav", in: "Desktop")

        // Act
        let saved = try await importer.importSong(from: untagged)

        // Assert: what the lyrics are found by stays
        let facts = try #require(workspace.facts(of: saved))
        #expect(facts.title == "Harbor Road")
        #expect(facts.artist == "The Tide")
    }

    @Test func aSongWhoseTracksWereDeletedKeepsItsFolderForItself() async throws {
        // Arrange: Song imported, then its tracks deleted to save space
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let longer = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source).folder
        for stems in SongFolder.stemsFolders(in: folder) {
            try FileManager.default.removeItem(at: stems)
        }

        // Act
        let wasImported = importer.songInLibrary(from: source)
        let another = try await importer.importSong(from: longer)
        let same = try await importer.importSong(from: source)

        // Assert: another song goes beside it; the same one, unasked,
        // brings it back
        #expect(wasImported == nil)
        #expect(another.folder.standardizedFileURL != folder.standardizedFileURL)
        #expect(another.title == "Song 2")
        #expect(same.folder.standardizedFileURL == folder.standardizedFileURL)
    }
}

/// Which folder a file of a name the library has goes to when what is there
/// can't be measured, or isn't a song.
@MainActor
struct SongImporterPlaceTests {
    @Test func aSongWhoseTracksCantBeMeasuredIsTheSameOnlyAtItsKeptLength() async throws {
        // Arrange: Song imported, then its drums damaged; a longer Song
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let longer = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source).folder
        try SongImporterAgainTests.damageTheDrums(of: folder)

        // Act
        let song = importer.songInLibrary(from: longer)
        let another = try await importer.importSong(from: longer)

        // Assert: told apart by the length the song keeps
        #expect(song == nil)
        #expect(another.title == "Song 2")
    }

    @Test func aFileThatCantBeMeasuredIsNeverASongInTheLibrary() async throws {
        // Arrange: Song imported; a file of its name that isn't audio
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        _ = try await importer.importSong(from: source)
        let damaged = workspace.url.appending(path: "Desktop/Song.m4a")
        try FileManager.default.createDirectory(
            at: damaged.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not audio".utf8).write(to: damaged)

        // Act
        let song = importer.songInLibrary(from: damaged)

        // Assert: never Song's, so never skipped
        #expect(song == nil)
    }

    @Test func twoSongsOfOneNameImportedAtOnceKeepFoldersOfTheirOwn() async throws {
        // Arrange: Song's import under way, its separation held
        let workspace = try Workspace()
        defer { workspace.remove() }
        let first = try workspace.writeSong(named: "Song.wav")
        let other = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let held = HeldSeparator()
        let importing = Task {
            try await SongImporter(
                library: workspace.library, songs: workspace.songs, separator: held
            )
            .importSong(from: first)
        }
        await held.untilStarted()

        // Act: another window imports the other Song meanwhile
        let otherSong = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: other)
        held.letGo()
        let firstSong = try await importing.value

        // Assert: each in its own folder, the other kept whole
        #expect(otherSong.folder.standardizedFileURL != firstSong.folder.standardizedFileURL)
        #expect(otherSong.title == "Song")
        #expect(firstSong.title == "Song 2")
        #expect(workspace.facts(of: otherSong)?.recordingSeconds == 4)
    }

    @Test func aSongMovedToTheTrashAsItIsSeparatedAgainIsSaidToBeThere() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let trash = FakeTrash(in: workspace)

        // Act: the song moved to the Trash as its tracks are made
        let (song, result) = try await Self.separatedAgain(in: workspace, trash: trash) {
            _ = try trash.trash($0)
        }

        // Assert: said, and no song made of new tracks alone
        #expect(throws: SongImporter.Failure.songInTheTrash) { try result.get() }
        #expect(!FileManager.default.fileExists(atPath: song.path(percentEncoded: false)))
    }

    @Test func aSongMovedOutOfTheLibraryAsItIsSeparatedAgainIsSaidWhereItIsNow() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let desktop = workspace.url.appending(path: "Desktop")
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)

        // Act: its folder moved in Finder as its tracks are made
        let (song, result) = try await Self.separatedAgain(in: workspace) {
            try FileManager.default.moveItem(
                at: $0, to: desktop.appending(path: $0.lastPathComponent))
        }

        // Assert: where it is now, not the Trash, and not made again
        let failure = try #require(Self.failure(of: result))
        guard case .songGone("Song", let now?) = failure else {
            Issue.record("said \(failure)")
            return
        }
        #expect(now.deletingLastPathComponent().lastPathComponent == "Desktop")
        #expect(!FileManager.default.fileExists(atPath: song.path(percentEncoded: false)))
    }

    @Test func aSongDeletedAsItIsSeparatedAgainIsSaidToBeGone() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }

        // Act
        let (song, result) = try await Self.separatedAgain(in: workspace) {
            try FileManager.default.removeItem(at: $0)
        }

        // Assert: gone, nowhere to be found, and not made again
        #expect(throws: SongImporter.Failure.songGone("Song", now: nil)) { try result.get() }
        #expect(!FileManager.default.fileExists(atPath: song.path(percentEncoded: false)))
    }

    @Test func aLibraryOutOfReachAsASongIsSeparatedAgainIsSaidSo() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let library = workspace.library.folder
        let unplugged = workspace.url.appending(path: "Unplugged")

        // Act: its disk disconnected as the song's tracks are made
        let (_, result) = try await Self.separatedAgain(in: workspace) { _ in
            try FileManager.default.moveItem(at: library, to: unplugged)
        }

        // Assert: said, and nothing made where the library was
        #expect(throws: SongImporter.Failure.libraryGone) { try result.get() }
        #expect(!FileManager.default.fileExists(atPath: library.path(percentEncoded: false)))
    }

    @Test func aSongMovedToTheTrashAsItsTracksAreWrittenIsntMadeAgain() async throws {
        // Arrange: a song separated again, moved to the Trash as its first
        // new track is written
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let trash = FakeTrash(in: workspace)
        let first = Mutex(true)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            trashItem: trash.trash,
            trashHolds: trash.holds(item:))

        // Act
        await #expect(throws: SongImporter.Failure.songInTheTrash) {
            _ = try await importer.importSong(
                from: source,
                stemSaved: { _ in
                    let isFirst = first.withLock { isFirst in
                        defer { isFirst = false }
                        return isFirst
                    }
                    guard isFirst else { return }
                    do {
                        _ = try trash.trash(song)
                    } catch {
                        Issue.record(error)
                    }
                })
        }

        // Assert: not made again
        #expect(!FileManager.default.fileExists(atPath: song.path(percentEncoded: false)))
    }

    @Test func artworkThatCantBeSavedOnceTheNewTracksAreInIsSaidApart() async throws {
        // Arrange: a song with artwork, separated again
        let workspace = try Workspace()
        defer { workspace.remove() }
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let source = try await workspace.writeTaggedSong(
            named: "Song.m4a", title: "Song", artist: "The Tide", artwork: png)
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let separator = HeldSeparator()
        let again = Task {
            try await SongImporter(
                library: workspace.library, songs: workspace.songs, separator: separator
            )
            .importSong(from: source)
        }
        await separator.untilStarted()

        // Act: its artwork made unwritable meanwhile
        let cover = song.appending(path: CoverArt.fileName(for: png))
        try FileManager.default.removeItem(at: cover)
        try FileManager.default.createDirectory(
            at: cover.appending(path: "in the way"), withIntermediateDirectories: true)
        separator.letGo()
        let result = await again.result

        // Assert: the new tracks in, and what wasn't saved named, and why
        guard
            case .tracksInWithout(.artwork(let unsaved, let why, .withTheTracks), let saved) =
                Self.failure(of: result)
        else {
            Issue.record("said \(String(describing: Self.failure(of: result)))")
            return
        }
        let listed = try #require(workspace.listed().first)
        #expect(saved.folder == song)
        #expect(unsaved == listed.id)
        #expect(why == .unwritable)
        #expect(saved.stems.folder.lastPathComponent == listed.stems?.folder.lastPathComponent)
        #expect(listed.isPlayable)
    }

    /// The song "Song", imported into `workspace`'s library, then
    /// separated again, `meanwhile` done to its folder as its tracks are
    /// made, with the Trash `trash` (the workspace's own unless given).
    /// Returns the song's folder and how the import ended.
    private static func separatedAgain(
        in workspace: Workspace, trash: FakeTrash? = nil,
        meanwhile: (URL) throws -> Void
    ) async throws -> (song: URL, result: Result<SavedSong, any Error>) {
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let trash = trash ?? FakeTrash(in: workspace)
        let separator = HeldSeparator()
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: separator,
            trashItem: trash.trash,
            trashHolds: trash.holds(item:))
        let again = Task { try await importer.importSong(from: source) }
        await separator.untilStarted()
        try meanwhile(song)
        separator.letGo()
        return (song, await again.result)
    }

    /// Why `result` failed, as the importer says.
    private static func failure(of result: Result<SavedSong, any Error>) -> SongImporter.Failure? {
        guard case .failure(let error) = result else { return nil }
        return error as? SongImporter.Failure
    }
}
