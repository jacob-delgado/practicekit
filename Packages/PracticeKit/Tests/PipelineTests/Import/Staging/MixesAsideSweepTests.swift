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

    /// How a damaged or edited note could name a folder that isn't its
    /// song's mixes put aside.
    enum Escape: String, CaseIterable, Sendable {
        /// A path up and out of the song's folder.
        case upward
        /// A path from the disk's root.
        case absolute
        /// A folder of the right name that links elsewhere.
        case linked
    }

    /// The note an import keeps of where it put mixes aside is a file a
    /// sweep reads back: one naming anything but a folder of the song's
    /// own of that name is unreadable, and nothing it names is moved,
    /// sent to the Trash or made the song's mixes.
    @Test(arguments: Escape.allCases)
    func aNoteNamingAFolderOutsideItsSongTouchesNothing(escape: Escape) async throws {
        // Arrange: a song in the journal, a folder beside it, and the
        // working folder of a run that ended noting that folder
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let saved = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            launch: ImportLaunch(on: mac)
        ).importSong(from: try workspace.writeSong(named: "Song.wav"))
        let id = try #require(SongID(folderName: saved.folder.lastPathComponent))
        let song = SongFolder.folder(of: id, in: workspace.library)
        let outside = SongFolder.songs(in: workspace.library).appending(path: "Outside")
        try ImportSweepTests.leave("keep.m4a", at: "Songs/Outside", in: workspace)
        let named: String
        switch escape {
        case .upward: named = "../Outside"
        case .absolute: named = outside.path(percentEncoded: false)
        case .linked:
            named = "Earlier mixes"
            try FileManager.default.createSymbolicLink(
                at: song.appending(path: named), withDestinationURL: outside)
        }
        let run = ".importing/\(mac)/\(UUID())"
        let left = workspace.library.folder.appending(path: "\(run)/\(UUID())")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data(id.folderName.utf8).write(to: left.appending(path: "song"))
        try JSONEncoder().encode(["folder": named, "newStems": "stems-\(UUID().uuidString)"])
            .write(to: left.appending(path: "mixes-aside"))
        try Data().write(
            to: workspace.library.folder.appending(path: "\(run)/\(ImportLaunch.lockFileName)"))
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = await ImportSweepTests.sweep(workspace, on: mac, trash: trash)

        // Assert: the folder outside where it was, none made the song's
        // mixes, nothing in the Trash, and the run's folder settled
        let kept = outside.appending(path: "keep.m4a").path(percentEncoded: false)
        let mixes = SongFolder.mixes(in: song).path(percentEncoded: false)
        #expect(FileManager.default.fileExists(atPath: kept))
        #expect(!FileManager.default.fileExists(atPath: mixes))
        #expect(trash.names.isEmpty)
        #expect(swept == SweptTracks())
        #expect(workspace.leftovers.isEmpty)
    }
}
