import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// Two windows importing one new song at once make one song: the second
/// places its song once the first has saved its own, finding it there.
@MainActor
struct NewSongTwoWindowsTests {
    /// The first window's new song is held as it moves in, as on a slow
    /// disk, while the second's separation ends: the second, finding the
    /// song the first saved, separates it again, not a second song of the
    /// title and length.
    @Test func twoWindowsImportingOneNewSongAtOnceMakeOneSong() async throws {
        // Arrange: no song yet, and two windows to import one file
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let windows = TwoNewSongs(songs: SongFolder.songs(in: workspace.library))
        let first = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: windows.movingTheFirstSongIn)
        let second = SongImporter(
            library: workspace.library, songs: workspace.songs,
            separator: windows.separatingOnceTheFirstMovesIn, moveItem: windows.movingTheSeconds)

        // Act
        async let firstSaved = first.importSong(from: source)
        async let secondSaved = second.importSong(from: source)
        let saved = try await (firstSaved, secondSaved)

        // Assert: one song, the file's, which both saved, by its name
        let songs = try workspace.listed()
        #expect(songs.map(\.name) == ["Song"])
        #expect(saved.0.folder.standardizedFileURL == saved.1.folder.standardizedFileURL)
        #expect(saved.0.title == "Song")
        #expect(saved.1.title == "Song")
    }

    /// A song of the title, of another length, deleted between the two
    /// windows' starts, numbers the first's song "Song 2" and not the
    /// second's: still one song, as the two wait on the file's title.
    @Test func twoWindowsImportingOneNewSongAsTheLibraryChangesMakeOneSong() async throws {
        // Arrange: a longer song of the title, the first window's new
        // song beside it held as it moves in, then the longer one deleted
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let longer = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let longerSong = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: longer).folder
        let windows = TwoNewSongs(songs: SongFolder.songs(in: workspace.library))
        let first = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: windows.movingTheFirstSongIn)
        let second = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: windows.movingTheSeconds)
        async let firstSaved = first.importSong(from: source)
        await windows.untilTheFirstMovesIn()
        try FileManager.default.removeItem(at: longerSong)

        // Act
        let secondSaved = try await second.importSong(from: source)
        let saved = try await (firstSaved, secondSaved)

        // Assert: one song, the first's, which both saved
        #expect(try workspace.listed().map(\.name) == ["Song 2"])
        #expect(saved.0.folder.standardizedFileURL == saved.1.folder.standardizedFileURL)
        #expect(saved.1.title == "Song 2")
    }
}

/// Two windows importing one new song: the first's song, as it moves into
/// the library's `songs`, waits until the second moves anything, or two
/// seconds, as on a slow disk; the second's separation ends once the
/// first's song is moving in.
private final class TwoNewSongs: Sendable {
    private let songs: URL
    private let firstMovingIn = AsyncStream<Void>.makeStream()
    private let secondMoved = DispatchSemaphore(value: 0)

    init(songs: URL) {
        self.songs = songs
    }

    /// Moves as the file system does; the first window's new song, about
    /// to move into the library, waits for the second window to move
    /// anything, two seconds at most.
    func movingTheFirstSongIn(_ source: URL, to destination: URL) throws {
        if destination.deletingLastPathComponent().standardizedFileURL
            == songs.standardizedFileURL
        {
            firstMovingIn.continuation.yield()
            _ = secondMoved.wait(timeout: .now() + .seconds(2))
        }
        try FileManager.default.moveItem(at: source, to: destination)
    }

    /// Moves as the file system does, letting the first window's song
    /// move in.
    func movingTheSeconds(_ source: URL, to destination: URL) throws {
        secondMoved.signal()
        try FileManager.default.moveItem(at: source, to: destination)
    }

    /// Returns once the first window's song is moving in, its import in
    /// its turn. Not with ``separatingOnceTheFirstMovesIn``, which waits
    /// for it too.
    func untilTheFirstMovesIn() async {
        for await _ in firstMovingIn.stream { return }
    }

    /// Separates as ``FakeSeparator`` does, once the first window's song
    /// is moving in.
    var separatingOnceTheFirstMovesIn: some StemSeparating {
        SeparatesAfterFirst(event: firstMovingIn.stream)
    }

    private struct SeparatesAfterFirst: StemSeparating {
        let event: AsyncStream<Void>

        func separate(
            _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
        ) async throws -> [Stem: AudioSamples] {
            for await _ in event { break }
            return try await FakeSeparator().separate(audio, progress: progress)
        }
    }
}
