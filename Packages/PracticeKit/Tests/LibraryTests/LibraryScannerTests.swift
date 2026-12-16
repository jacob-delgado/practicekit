import Foundation
import Library
import PracticeVocabulary
import Testing

struct LibraryScannerTests {
    @Test func findsTheSongsInTheSongsFolderSortedByTitle() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let warning = try folder.writeSong(title: "19 Warning")
        try folder.write(
            #"{"title": "19 Warning", "bpm": 123.0}"#, at: "\(folder.songPath(warning))/info.json")
        let sweet = try folder.writeSong(title: "02 Sweet Disposition")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(songs.map(\.name) == ["02 Sweet Disposition", "19 Warning"])
        #expect(songs.map(\.id) == [sweet, warning])
        #expect(songs.map(\.relativePath) == [folder.songPath(sweet), folder.songPath(warning)])
        #expect(songs[1].info.tempoBPM == 123.0)
    }

    @Test func aSongWhoseStemsWereDeletedIsListedWithoutStems() throws {
        // Arrange: Storage's Delete Separated Tracks keeps the mixes and info
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song", stems: false)
        try folder.write(at: "\(folder.songPath(id))/mixes/Song - drums only.m4a")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        let song = try #require(songs.first)
        #expect(songs.count == 1)
        #expect(song.stems == nil)
        #expect(song.isPlayable == false)
    }

    @Test func onlyAFolderNamedForASongsIDIsASong() throws {
        // Arrange: a song, and folders a person or Finder made beside it
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        try folder.writeStems(in: "Harbor Road/stems", fileExtension: "flac")
        try folder.writeStems(in: "Songs/Harbor Road/stems-1", fileExtension: "flac")
        try folder.writeStems(
            in: "Songs/\(UUID().uuidString.lowercased())/stems-1", fileExtension: "flac")
        try folder.writeStems(in: "Songs/\(id.folderName) copy/stems-1", fileExtension: "flac")
        try folder.write(at: "Songs/\(UUID().uuidString)")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(songs.map(\.id) == [id])
        #expect(songs.first?.isPlayable == true)
    }

    @Test func aSongPlaysItsCompleteTracks() throws {
        // Arrange: tracks half made, beside the song's whole ones
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        try folder.write(at: "\(folder.songPath(id))/stems-\(UUID().uuidString)/drums.flac")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        let stems = try #require(songs.first?.stems)
        #expect(
            FileManager.default.fileExists(
                atPath: stems.url(for: .vocals).path(percentEncoded: false)))
    }

    @Test func aSongWithoutATitleIsSaidToHaveNone() throws {
        // Arrange: its details lost
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeSong()

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(songs.map(\.name) == ["A song without a name"])
    }

    @Test func aSongThatCannotBeOpenedIsSkippedAndNamed() throws {
        // Arrange: a song, and one PracticeKit may not open
        let folder = try TemporaryFolder()
        let open = try folder.writeSong(title: "Song")
        let closed = try folder.writeSong(title: "Other")
        let locked = folder.url.appending(path: folder.songPath(closed)).path(percentEncoded: false)
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: locked)
            } catch {
                Issue.record(error)
            }
            folder.remove()
        }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)

        // Act
        let scan = try LibraryScanner.scan(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(scan.songs.map(\.id) == [open])
        #expect(scan.unopenedFolders == [folder.songPath(closed)])
    }

    @Test func everySongOrNoneRefusesALibraryWithASongItCantOpen() throws {
        // Arrange: a song, and one PracticeKit may not open
        let folder = try TemporaryFolder()
        try folder.writeSong(title: "Song")
        let closed = try folder.writeSong(title: "Other")
        let locked = folder.url.appending(path: folder.songPath(closed)).path(percentEncoded: false)
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: locked)
            } catch {
                Issue.record(error)
            }
            folder.remove()
        }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)

        // Act & Assert: work that needs every song (taking in a reply
        // that names one) never goes on with some
        #expect(throws: LibraryProblems.FoldersNotOpened.self) {
            try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))
        }
    }

    @Test func aScanInTheBackgroundFindsWhatAScanAtOnceDoes() async throws {
        // Arrange: a song with its info, as a window lists it
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong()
        try folder.write(#"{"bpm": 123.0}"#, at: "\(folder.songPath(id))/info.json")
        let location = LibraryLocation(folder: folder.url)

        // Act
        let scan = try await LibraryScanner.scanInBackground(in: location)

        // Assert
        #expect(scan == (try LibraryScanner.scan(in: location)))
        #expect(scan.songs.first?.info.tempoBPM == 123.0)
    }

    @Test func aLibraryThatDoesNotExistYetIsEmpty() throws {
        // Arrange: before the first import
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let missing = LibraryLocation(folder: folder.url.appending(path: "Nothing Here"))

        // Act
        let songs = try LibraryScanner.songs(in: missing)

        // Assert
        #expect(songs.isEmpty)
    }

    @Test(arguments: ["cover.jpg", "cover.png"])
    func aSongCarriesTheCoverArtSavedBesideIt(file: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        try folder.write("image", at: "\(folder.songPath(id))/\(file)")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(songs.first?.coverArt?.lastPathComponent == file)
    }

    @Test func aSongWithoutCoverArtHasNone() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeSong(title: "Song")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(songs.first?.coverArt == nil)
    }

    @Test func pngArtworkIsSavedAsPNGAndOtherArtworkAsJPEG() {
        // Arrange
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A])
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0])

        // Act
        let names = [CoverArt.fileName(for: png), CoverArt.fileName(for: jpeg)]

        // Assert
        #expect(names == ["cover.png", "cover.jpg"])
    }
}

/// What a window lists of its library, read after it opens: not read yet
/// is not empty, so its screens wait rather than say there are no songs.
struct SongListingTests {
    private let song = Song(
        id: SongID(),
        folder: URL(filePath: "/Music/PracticeKit/Songs/Harbor Road", directoryHint: .isDirectory),
        stems: nil, info: SongInfo(title: "Harbor Road"), coverArt: nil)

    @Test func aFirstReadThatFailsListsNoSongs() {
        // Arrange
        let listing = SongListing.notYetRead

        // Act
        let failed = listing.afterFailedRead()

        // Assert: screens stop waiting, and the problem is said apart
        #expect(failed == .listed([]))
    }

    @Test func aReadAgainThatFailsKeepsTheSongsListed() {
        // Arrange
        let listing = SongListing.listed([song])

        // Act
        let failed = listing.afterFailedRead()

        // Assert
        #expect(failed == .listed([song]))
        #expect(failed.songs == [song])
    }

    @Test func nothingIsListedUntilTheFirstRead() {
        // Arrange
        let listing = SongListing.notYetRead

        // Act
        let songs = listing.songs

        // Assert
        #expect(songs.isEmpty)
        #expect(listing != .listed([]))
    }
}

/// A window's read of its songs, given up for a later one.
struct LibraryScannerCancellationTests {
    @Test func aReadGivenUpStopsBeforeReadingTheSongs() async throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeSong(title: "Song")
        let location = LibraryLocation(folder: folder.url)

        // Act: a read whose task was given up as it began
        let read = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await LibraryScanner.scanInBackground(in: location)
        }.result

        // Assert
        #expect(throws: CancellationError.self) { try read.get() }
    }
}
