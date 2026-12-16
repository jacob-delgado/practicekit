import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// What an import tells the journal, and when: a new song is begun before
/// its folder moves in, so a crash leaves a record to finish, and
/// finished once it is in, so it is listed only whole. What the journal
/// refuses leaves the library as an import that failed there would.
@MainActor
struct ImportedSongsTests {
    @Test func aNewSongIsBegunBeforeItsFolderMovesInAndFinishedOnceItIs() async throws {
        // Arrange: the library looked at as each step is taken
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Harbor Road.wav")
        let library = workspace.library
        var songsAsTaken: [KeptSongs.Step: Int] = [:]
        workspace.songs.onStep = { step in
            songsAsTaken[step] = Self.songFolders(in: library)
        }

        // Act
        _ = try await SongImporter(
            library: library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source)

        // Assert: begun with no folder in, finished with it in
        #expect(workspace.songs.calls == ["begin", "finish"])
        #expect(songsAsTaken == [.begin: 0, .finish: 1])
        #expect(try workspace.listed().map(\.name) == ["Harbor Road"])
    }

    @Test func aNewSongIsKeptAsItWasFound() async throws {
        // Arrange: a file tagged with its title and artist
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try await workspace.writeTaggedSong(
            named: "01 Track.m4a", title: "Harbor Road", artist: "The Tide", artwork: Data())

        // Act
        let saved = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source)

        // Assert: its tags, its length and the tracks it plays
        let facts = try #require(workspace.facts(of: saved))
        #expect(facts.title == "Harbor Road")
        #expect(facts.artist == "The Tide")
        #expect(abs(facts.recordingSeconds - 2) < 0.1)
        #expect(
            SongFolder.stems(facts.stemsID, in: saved.folder).lastPathComponent
                == saved.stems.folder.lastPathComponent)
    }

    @Test func aNumberedSongImportedAgainKeepsItsTitle() async throws {
        // Arrange: two songs of one title, the second "Song 2"
        let workspace = try Workspace()
        defer { workspace.remove() }
        let first = try workspace.writeSong(named: "Song.wav")
        let second = try workspace.writeSong(named: "Song.wav", in: "Desktop", seconds: 4)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        _ = try await importer.importSong(from: first)
        let numbered = try await importer.importSong(from: second)

        // Act: the second separated again, from its file titled "Song"
        let again = try await importer.importSong(from: second)

        // Assert: the same song, still "Song 2", its new tracks named
        #expect(again.folder == numbered.folder)
        #expect(again.title == "Song 2")
        #expect(workspace.facts(of: again)?.title == "Song 2")
        #expect(workspace.facts(of: again)?.stemsID != nil)
        #expect(
            SongFolder.stemsFolders(in: again.folder).map(\.lastPathComponent)
                == [again.stems.folder.lastPathComponent])
        #expect(try workspace.listed().map(\.name) == ["Song", "Song 2"])
    }

    @Test func aJournalThatCantBeginLeavesNoSong() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        workspace.songs.failing = [.begin]

        // Act
        await #expect(throws: KeptSongs.Refused.self) {
            _ = try await SongImporter(
                library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
            ).importSong(from: source)
        }

        // Assert: no folder moved in, nothing left behind
        #expect(Self.songFolders(in: workspace.library) == 0)
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func aJournalThatCantFinishLeavesTheSongPartlyImported() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        workspace.songs.failing = [.finish]

        // Act
        var failure: SongImporter.Failure?
        do {
            _ = try await SongImporter(
                library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
            ).importSong(from: source)
        } catch let refused as SongImporter.Failure {
            failure = refused
        }

        // Assert: in the library, its details not saved, unlisted until
        // a listing finds its folder
        guard case .tracksInWithout(.details, let song) = failure else {
            Issue.record("said \(String(describing: failure))")
            return
        }
        #expect(Self.songFolders(in: workspace.library) == 1)
        #expect(SongFolder.stemsFolders(in: song.folder).count == 1)
        #expect(try workspace.listed().isEmpty)
    }

    @Test func aNewSongThatCantMoveInIsForgotten() async throws {
        // Arrange: the song's folder can't move into the library
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: FileMoves(failing: .only(1)).move)

        // Act
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: begun, then forgotten, no record left with no folder
        // ever to find; nothing left behind
        #expect(workspace.songs.calls == ["begin", "abandon"])
        #expect(workspace.songs.songs.isEmpty)
        #expect(workspace.leftovers.isEmpty)
    }

    /// A song the journal can't forget, closed as the import fails, keeps
    /// its working folder, so the next sweep forgets it then.
    @Test func aSongTheJournalCantForgetIsForgottenByTheNextSweep() async throws {
        // Arrange: the song's folder can't move in, nor the journal forget
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: FileMoves(failing: .only(1)).move)
        workspace.songs.failing = [.abandon]

        // Act: the import fails
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: begun, its working folder kept
        #expect(workspace.songs.songs.count == 1)
        #expect(!workspace.leftovers.isEmpty)

        // Act: the journal open again, a window sweeps
        workspace.songs.failing = []
        await importer.sweepEarlierLaunches()

        // Assert: forgotten, and nothing left behind
        #expect(workspace.songs.songs.isEmpty)
        #expect(workspace.leftovers.isEmpty)
    }

    /// How many songs' folders `library` holds.
    private static func songFolders(in library: LibraryLocation) -> Int {
        do {
            return try SongFolder.songFolders(in: library).count
        } catch {
            // No Songs folder yet: none.
            return 0
        }
    }
}
