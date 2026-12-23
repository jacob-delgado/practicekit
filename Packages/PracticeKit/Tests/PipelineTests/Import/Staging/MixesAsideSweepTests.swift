import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// The mixes of a song separated again, put aside before its old tracks
/// go, settled by the next sweep when a crash leaves them aside: back,
/// or on to the Trash, as the journal names the tracks they were made
/// from or not.
@MainActor
struct MixesAsideSweepTests {
    /// A crash as a song is separated again, after its mixes were put
    /// aside and before the old tracks went, leaves the mixes aside: the
    /// next sweep puts them back while the journal names the old tracks,
    /// which they were made from, and sends them to the Trash once it
    /// names the new.
    @Test(arguments: [false, true])
    func aCrashAsTracksAreReplacedLeavesTheMixesToTheNextSweep(
        journalNamedTheNew: Bool
    ) async throws {
        // Arrange: a song with a mix, separated again on this Mac, and the
        // library as the journal was asked to name the new tracks: a copy
        // of it, the run stopped dead there, its journal named or not
        let workspace = try Workspace()
        defer { workspace.remove() }
        let crashed = try Workspace()
        defer { crashed.remove() }
        let mac = UUID().uuidString
        let source = try workspace.writeSong(named: "Song.wav")
        let saved = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            launch: ImportLaunch(on: mac)
        ).importSong(from: source)
        let mixes = "Songs/\(saved.folder.lastPathComponent)/mixes"
        try ImportSweepTests.leave("Song - no guitar.m4a", at: mixes, in: workspace)
        let id = try #require(SongID(folderName: saved.folder.lastPathComponent))
        let old = try #require(workspace.songs.songs[id]?.found)
        var copyFailure: (any Error)?
        workspace.songs.onStep = { step in
            guard step == .updateFound else { return }
            do {
                try FileManager.default.copyItem(
                    at: workspace.library.folder, to: crashed.library.folder)
            } catch {
                copyFailure = error
            }
        }
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            launch: ImportLaunch(on: mac), trashItem: FakeTrash(in: workspace).trash
        ).importSong(from: source)
        if let copyFailure { throw copyFailure }
        try crashed.songs.begin(old)
        try crashed.songs.finish(id)
        if journalNamedTheNew {
            try crashed.songs.updateFound(try #require(workspace.songs.songs[id]?.found))
        }
        let trash = FakeTrash(in: crashed)
        let song = SongFolder.folder(of: id, in: crashed.library)

        // Act: a window opens the library again
        await ImportSweepTests.sweep(crashed, on: mac, trash: trash)

        // Assert: back as the song's mixes, or in the Trash; never left
        // aside, and nothing left of the import
        let mix = SongFolder.mixes(in: song).appending(path: "Song - no guitar.m4a")
        let mixIsBack = FileManager.default.fileExists(atPath: mix.path(percentEncoded: false))
        #expect(mixIsBack == !journalNamedTheNew)
        #expect(trash.holds("Earlier mixes of Song/Song - no guitar.m4a") == journalNamedTheNew)
        #expect(
            !FileManager.default.fileExists(
                atPath: song.appending(path: "Earlier mixes").path(percentEncoded: false)))
        #expect(crashed.leftovers.isEmpty)
    }
}
