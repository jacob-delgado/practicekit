import Foundation
import Library
import Pipeline
import PracticeVocabulary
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

    @Test func aFileThatIsGoneIsMissingNotUnreadable() async throws {
        // Arrange: as a song on a disk ejected after it was queued
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.url.appending(path: "Gone.m4a")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())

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

/// Which folder a file of a name the library has goes to when what is there
/// can't be measured, or isn't a song.
struct SongImporterPlaceTests {
    @Test func aSongWhoseTracksCantBeMeasuredIsTheSameOnlyAtItsKeptLength() async throws {
        // Arrange: Song imported, then its drums damaged; a longer Song
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let longer = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source)
        let stems = try #require(StemFiles.find(in: folder.appending(path: "stems")))
        try Data("not audio".utf8).write(to: stems.url(for: .drums))

        // Act
        let song = importer.songInLibrary(from: longer)
        let destination = importer.destination(for: longer)

        // Assert: told apart by the length the song keeps
        #expect(song == nil)
        #expect(destination.lastPathComponent == "Song 2")
    }

    @Test func aFileThatCantBeMeasuredIsNeverASongInTheLibrary() async throws {
        // Arrange: Song imported; a file of its name that isn't audio
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        _ = try await importer.importSong(from: source)
        let damaged = workspace.url.appending(path: "Desktop/Song.m4a")
        try FileManager.default.createDirectory(
            at: damaged.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not audio".utf8).write(to: damaged)

        // Act
        let song = importer.songInLibrary(from: damaged)
        let destination = importer.destination(for: damaged)

        // Assert: never Song's, so never skipped or put in its folder
        #expect(song == nil)
        #expect(destination.lastPathComponent == "Song 2")
    }

    @Test func aSongWithNoTracksOrKeptLengthIsAskedAbout() async throws {
        // Arrange: Song imported before its length was kept, then its
        // tracks deleted; a longer Song
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let longer = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source)
        try FileManager.default.removeItem(at: folder.appending(path: "stems"))
        try Data(#"{"bpm": 92}"#.utf8).write(to: SongInfo.url(in: folder))

        // Act
        let song = importer.songInLibrary(from: longer)

        // Assert: it may be the song, so Import Again asks before using
        // its folder
        #expect(song == "Song")
    }

    @Test func aSongThatMayBeTheFilesGivesWayToOneThatIs() async throws {
        // Arrange: Song, then a longer Song beside it as Song 2; then
        // Song's tracks deleted, with no length kept
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let longer = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())
        let folder = try await importer.importSong(from: source)
        _ = try await importer.importSong(from: longer)
        try FileManager.default.removeItem(at: folder.appending(path: "stems"))
        try Data(#"{"bpm": 92}"#.utf8).write(to: SongInfo.url(in: folder))

        // Act
        let song = importer.songInLibrary(from: longer)

        // Assert: the song as long, not the one that can't be told
        #expect(song == "Song 2")
    }

    @Test func twoSongsOfOneNameImportedAtOnceKeepFoldersOfTheirOwn() async throws {
        // Arrange: Song's import under way, its separation held
        let workspace = try Workspace()
        defer { workspace.remove() }
        let first = try workspace.writeSong(named: "Song.wav")
        let other = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let held = HeldSeparator()
        let importing = Task {
            try await SongImporter(library: workspace.library, separator: held)
                .importSong(from: first)
        }
        await held.untilStarted()

        // Act: another window imports the other Song meanwhile
        let otherFolder = try await SongImporter(
            library: workspace.library, separator: FakeSeparator()
        ).importSong(from: other)
        held.letGo()
        let firstFolder = try await importing.value

        // Assert: each in its own folder, the other kept whole
        #expect(otherFolder.lastPathComponent == "Song")
        #expect(firstFolder.lastPathComponent == "Song 2")
        #expect(SongInfo.load(from: SongInfo.url(in: otherFolder)).durationSeconds == 4)
    }

    @Test func aFolderOfSongsIsNeverImportedInto() throws {
        // Arrange: an album's folder holding a song, and a file of its name
        let workspace = try Workspace()
        defer { workspace.remove() }
        let track = workspace.library.folder.appending(path: "Album/Track")
        try FileManager.default.createDirectory(at: track, withIntermediateDirectories: true)
        try Data(#"{"bpm": 92}"#.utf8).write(to: SongInfo.url(in: track))
        let album = try workspace.writeSong(named: "Album.wav")
        let importer = SongImporter(library: workspace.library, separator: FakeSeparator())

        // Act
        let destination = importer.destination(for: album)

        // Assert: beside it, so the album's songs stay listed
        #expect(destination.lastPathComponent == "Album 2")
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

    @Test func aSongRenamedAsItIsSeparatedAgainIsSaidWhereItIsNow() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let renamed = workspace.library.folder.appending(path: "Song (old)")

        // Act: its folder renamed in Finder as its tracks are made
        let (song, result) = try await Self.separatedAgain(in: workspace) {
            try FileManager.default.moveItem(at: $0, to: renamed)
        }

        // Assert: where it is now, not the Trash, and not made again
        let failure = try #require(Self.failure(of: result))
        guard case .songGone("Song", let now?) = failure else {
            Issue.record("said \(failure)")
            return
        }
        #expect(now.lastPathComponent == "Song (old)")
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
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let trash = FakeTrash(in: workspace)
        let first = Mutex(true)
        let importer = SongImporter(
            library: workspace.library, separator: FakeSeparator(), trashItem: trash.trash,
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

    @Test func whatCantBeSavedOnceTheNewTracksAreInIsSaidApart() async throws {
        // Arrange: a song separated again
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let separator = HeldSeparator()
        let again = Task {
            try await SongImporter(library: workspace.library, separator: separator)
                .importSong(from: source)
        }
        await separator.untilStarted()

        // Act: its info made unwritable meanwhile
        let info = SongInfo.url(in: song)
        try FileManager.default.removeItem(at: info)
        try FileManager.default.createDirectory(at: info, withIntermediateDirectories: true)
        separator.letGo()
        let result = await again.result

        // Assert: the new tracks in, and what wasn't saved named
        #expect(throws: SongImporter.Failure.tracksInWithout(.details, song: song)) {
            try result.get()
        }
        #expect(try LibraryScanner.songs(in: workspace.library).first?.isPlayable == true)
    }

    /// The song "Song", imported into `workspace`'s library, then
    /// separated again, `meanwhile` done to its folder as its tracks are
    /// made, with the Trash `trash` (the workspace's own unless given).
    /// Returns the song's folder and how the import ended.
    private static func separatedAgain(
        in workspace: Workspace, trash: FakeTrash? = nil,
        meanwhile: (URL) throws -> Void
    ) async throws -> (song: URL, result: Result<URL, any Error>) {
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let trash = trash ?? FakeTrash(in: workspace)
        let separator = HeldSeparator()
        let importer = SongImporter(
            library: workspace.library, separator: separator, trashItem: trash.trash,
            trashHolds: trash.holds(item:))
        let again = Task { try await importer.importSong(from: source) }
        await separator.untilStarted()
        try meanwhile(song)
        separator.letGo()
        return (song, await again.result)
    }

    /// Why `result` failed, as the importer says.
    private static func failure(of result: Result<URL, any Error>) -> SongImporter.Failure? {
        guard case .failure(let error) = result else { return nil }
        return error as? SongImporter.Failure
    }
}
