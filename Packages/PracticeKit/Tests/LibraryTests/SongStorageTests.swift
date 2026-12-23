import Foundation
import Library
import PracticeVocabulary
import Testing

struct SongStorageTests {
    private static func song(in folder: TemporaryFolder) throws -> Song {
        try #require(try folder.songs().first)
    }

    @Test func stemsAndMixesAreMeasuredSeparately() throws {
        // Arrange: 40 KB of stems and 10 KB of mixes
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song", stems: false)
        let path = folder.songPath(id)
        for stem in ["drums", "bass", "other", "vocals"] {
            try folder.write(
                String(repeating: "s", count: 10_000), at: "\(path)/stems-1/\(stem).flac")
        }
        try folder.write(String(repeating: "m", count: 10_000), at: "\(path)/mixes/Song.m4a")
        let song = try Self.song(in: folder)

        // Act
        let storage = SongStorage.measure(song)

        // Assert: allocated space is at least the bytes written
        #expect(storage.stems >= 40_000)
        #expect(storage.mixes >= 10_000 && storage.mixes < storage.stems)
    }

    /// A Trash of the test's own, which keeps what it was handed.
    private struct Trash {
        let folder: TemporaryFolder
        private(set) var trashed: [String] = []

        init() throws { folder = try TemporaryFolder() }

        mutating func take(_ url: URL) throws {
            trashed.append(url.lastPathComponent)
            try FileManager.default.moveItem(
                at: url, to: folder.url.appending(path: url.lastPathComponent))
        }
    }

    @Test func deletingStemsMovesThemToTheTrashAndTheSongCannotPlay() throws {
        // Arrange: tracks made twice, the first set half made
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        try folder.write(at: "\(folder.songPath(id))/stems-1/drums.flac")
        try folder.write(at: "\(folder.songPath(id))/mixes/Song.m4a")
        let song = try Self.song(in: folder)
        var trash = try Trash()
        defer { trash.folder.remove() }

        // Act
        try SongStorage.trashStems(of: song, ifStill: try FolderIdentity(of: song.folder)) {
            try trash.take($0)
        }

        // Assert: every set in the Trash, the song listed still, its
        // mixes kept
        let after = try Self.song(in: folder)
        #expect(trash.trashed.count == 2)
        #expect(trash.trashed.allSatisfy { $0.hasPrefix("stems-") })
        #expect(after.name == "Song")
        #expect(!after.isPlayable)
        #expect(
            FileManager.default.fileExists(
                atPath: after.folder.appending(path: "mixes/Song.m4a").path))
    }

    @Test func aSongMovedAwayKeepsItsTracks() throws {
        // Arrange: the song chosen from a list, then its folder moved away
        // and another put in its place
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        let chosen = try Self.song(in: folder)
        let identity = try FolderIdentity(of: chosen.folder)
        let away = try TemporaryFolder()
        defer { away.remove() }
        try FileManager.default.moveItem(at: chosen.folder, to: away.url.appending(path: "Song"))
        try folder.writeSong(id, title: "Song")
        var trash = try Trash()
        defer { trash.folder.remove() }

        // Act & Assert: refused, and the other folder's tracks stay
        #expect(throws: SongStorage.DeletionFailure.songChanged) {
            try SongStorage.trashStems(of: chosen, ifStill: identity) { try trash.take($0) }
        }
        #expect(trash.trashed.isEmpty)
        #expect(try Self.song(in: folder).isPlayable)
    }

    @Test func aSongMovedAwayKeepsItsMixes() throws {
        // Arrange: the song chosen, then another folder put in its place
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        let chosen = try Self.song(in: folder)
        let identity = try FolderIdentity(of: chosen.folder)
        try FileManager.default.removeItem(at: chosen.folder)
        try folder.writeSong(id, title: "Song")
        try folder.write("mix", at: "\(folder.songPath(id))/mixes/Song.m4a")

        // Act & Assert
        #expect(throws: SongStorage.DeletionFailure.songChanged) {
            try SongStorage.deleteMixes(of: chosen, ifStill: identity, earlierMixes: .forGood)
        }
        #expect(SongStorage.measure(try Self.song(in: folder)).mixes > 0)
    }

    @Test func deletingMixesKeepsTheStems() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        try folder.write("mix", at: "\(folder.songPath(id))/mixes/Song.m4a")
        let song = try Self.song(in: folder)

        // Act
        try SongStorage.deleteMixes(
            of: song, ifStill: try FolderIdentity(of: song.folder), earlierMixes: .forGood)

        // Assert
        let after = try Self.song(in: folder)
        #expect(after.isPlayable)
        #expect(SongStorage.measure(after).mixes == 0)
    }

    /// The song's folder written with 10 KB of mixes, and 10 KB in each
    /// of two folders put aside, made from tracks since made again.
    private static func songWithMixesAside(in folder: TemporaryFolder) throws -> Song {
        let id = try folder.writeSong(title: "Song")
        let path = folder.songPath(id)
        let mix = String(repeating: "m", count: 10_000)
        for mixes in ["mixes", "Earlier mixes", "Earlier mixes 2"] {
            try folder.write(mix, at: "\(path)/\(mixes)/Song.m4a")
        }
        return try Self.song(in: folder)
    }

    /// Mixes put aside, made from tracks since made again, are the song's
    /// mixes too, counted with them, and counted apart, as Export can't
    /// make them again.
    @Test func mixesPutAsideAreCountedWithTheMixesAndApart() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let song = try Self.songWithMixesAside(in: folder)

        // Act
        let measured = SongStorage.measure(song)

        // Assert: all three counted, the two aside apart
        #expect(measured.mixes >= 30_000)
        #expect(measured.earlierMixes.files == 2)
        #expect(measured.earlierMixes.bytes >= 20_000 && measured.earlierMixes.bytes < 30_000)
    }

    /// Mixes put aside go to the Trash as the mixes are deleted, where
    /// the disk has one, as Export can't make them again; the rest are
    /// deleted.
    @Test func mixesPutAsideGoToTheTrashWhereTheDiskHasOne() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let song = try Self.songWithMixesAside(in: folder)
        var trash = try Trash()
        defer { trash.folder.remove() }

        // Act
        try SongStorage.deleteMixes(
            of: song, ifStill: try FolderIdentity(of: song.folder),
            earlierMixes: .toTheTrash { try trash.take($0) })

        // Assert: the two aside in the Trash, the mixes gone, the tracks kept
        let after = try Self.song(in: folder)
        let left = try FileManager.default.contentsOfDirectory(
            atPath: after.folder.path(percentEncoded: false))
        #expect(trash.trashed.sorted() == ["Earlier mixes", "Earlier mixes 2"])
        #expect(!left.contains { $0 == "mixes" || $0.hasPrefix("Earlier mixes") })
        #expect(after.isPlayable)
    }

    /// On a disk without a Trash, mixes put aside are deleted with the
    /// mixes, as the person was told, never left unseen.
    @Test func mixesPutAsideAreDeletedForGoodOnADiskWithoutATrash() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let song = try Self.songWithMixesAside(in: folder)

        // Act
        try SongStorage.deleteMixes(
            of: song, ifStill: try FolderIdentity(of: song.folder), earlierMixes: .forGood)

        // Assert: all three gone, the tracks kept
        let after = try Self.song(in: folder)
        let left = try FileManager.default.contentsOfDirectory(
            atPath: after.folder.path(percentEncoded: false))
        #expect(!left.contains { $0 == "mixes" || $0.hasPrefix("Earlier mixes") })
        #expect(SongStorage.measure(after).mixes == 0)
        #expect(after.isPlayable)
    }

    @Test func deletingWhatIsNotThereDoesNothing() throws {
        // Arrange: stems only
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeSong(title: "Song")
        let song = try Self.song(in: folder)

        // Act & Assert
        try SongStorage.deleteMixes(
            of: song, ifStill: try FolderIdentity(of: song.folder), earlierMixes: .forGood)
        #expect(try Self.song(in: folder).isPlayable)
    }

    @Test func removingASongMovesItsWholeFolderToTheTrash() throws {
        // Arrange: a song beside another
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeSong(title: "Song")
        try folder.writeSong(title: "Other")
        let library = LibraryLocation(folder: folder.url)
        let song = try #require(try folder.songs().first { $0.name == "Song" })
        var trashed: [URL] = []

        // Act
        let inTrash = folder.url.appending(path: ".Trash")
        let went = try SongStorage.moveToTrash(song.id, in: library) { url in
            trashed.append(url)
            try FileManager.default.moveItem(at: url, to: inTrash)
            return inTrash
        }

        // Assert: the song's folder, all of it, and nothing else
        #expect(trashed.map(\.lastPathComponent) == [song.folder.lastPathComponent])
        #expect(went == inTrash)
        #expect(try folder.songs().map(\.name) == ["Other"])
    }

    @Test func aSongIsMovedToTheTrashByItsOwnFolderAlone() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let library = LibraryLocation(folder: folder.url)
        let id = SongID()
        var trashed: [URL] = []

        // Act
        _ = try SongStorage.moveToTrash(id, in: library) { url in
            trashed.append(url)
            return url
        }

        // Assert: its own folder in Songs, never the library
        #expect(trashed == [SongFolder.folder(of: id, in: library)])
    }

    @Test func aMissingFolderTakesNoSpace() {
        // Act
        let bytes = FolderSize.bytes(in: URL(filePath: "/nonexistent/\(UUID().uuidString)"))

        // Assert
        #expect(bytes == 0)
    }

    /// Put Back moves a song's folder from where it went in the Trash
    /// into the library's Songs folder, as its ID names it.
    @Test func aSongIsPutBackFromTheTrash() throws {
        // Arrange
        let library = try TemporaryFolder()
        defer { library.remove() }
        let trash = try TemporaryFolder()
        defer { trash.remove() }
        let id = SongID()
        try trash.write("tracks", at: "Harbor Road/stems-1/drums.flac")
        let trashed = trash.url.appending(path: "Harbor Road", directoryHint: .isDirectory)

        // Act
        try SongStorage.putBack(id, from: trashed, in: library.library)

        // Assert
        let back = SongFolder.folder(of: id, in: library.library)
        #expect(
            FileManager.default.fileExists(atPath: back.appending(path: "stems-1/drums.flac").path))
        #expect(!FileManager.default.fileExists(atPath: trashed.path))
    }

    /// Put Back moves nothing over a song's folder back in the library
    /// already, from a Trash that no longer holds it, or from a drive
    /// that isn't connected, saying which.
    @Test(arguments: [
        PutBackFailure.inLibraryAlready, .goneFromTrash, .driveNotConnected("Gig Drive"),
    ])
    func putBackIsRefusedWhereItCantMove(_ failure: PutBackFailure) throws {
        // Arrange
        let library = try TemporaryFolder()
        defer { library.remove() }
        let trash = try TemporaryFolder()
        defer { trash.remove() }
        let id = SongID()
        try trash.write("tracks", at: "Harbor Road/stems-1/drums.flac")
        var trashed = trash.url.appending(path: "Harbor Road", directoryHint: .isDirectory)
        switch failure {
        case .inLibraryAlready: try library.write("tracks", at: "\(library.songPath(id))/x.flac")
        case .goneFromTrash: try FileManager.default.removeItem(at: trashed)
        case .driveNotConnected:
            trashed = URL(filePath: "/Volumes/Gig Drive/.Trashes/501/Harbor Road")
        case .couldNotMove: break
        }

        // Act & Assert
        #expect(throws: failure) {
            try SongStorage.putBack(id, from: trashed, in: library.library)
        }
    }

    /// A put back refused because the folder went from the Trash, or
    /// came back to the library, since the list was read means the list
    /// is out of date; a drive away or a move refused doesn't.
    @Test(arguments: [
        (PutBackFailure.goneFromTrash, true), (.inLibraryAlready, true),
        (.driveNotConnected("Gig Drive"), false), (.couldNotMove, false),
    ])
    func aPutBackRefusedForAFolderMovedSinceOutdatesTheList(
        failure: PutBackFailure, outdates: Bool
    ) {
        // Act & Assert
        #expect(failure.outdatesTheList == outdates)
    }
}
