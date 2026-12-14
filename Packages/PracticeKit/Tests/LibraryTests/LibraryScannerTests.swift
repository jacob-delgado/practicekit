import Foundation
import Library
import Testing

struct LibraryScannerTests {
    @Test func findsSongsInNestedFoldersSortedByName() throws {
        // Arrange: the layout make_practice_tracks.py writes
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "sub/19 Warning", fileExtension: "flac")
        try folder.write(#"{"bpm": 123.0}"#, at: "sub/19 Warning/info.json")
        try folder.writeStems(in: "02 Sweet Disposition", fileExtension: "wav")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(songs.map(\.name) == ["02 Sweet Disposition", "19 Warning"])
        #expect(songs.map(\.relativePath) == ["02 Sweet Disposition", "sub/19 Warning"])
        #expect(songs[1].info.tempoBPM == 123.0)
    }

    @Test func aSongWhoseStemsWereDeletedIsListedWithoutStems() throws {
        // Arrange: the script's --delete-stems keeps only mixes and info.json
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write(at: "Song/mixes/Song - drums only.m4a")
        try folder.write(#"{"bpm": 90}"#, at: "Song/info.json")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        let song = try #require(songs.first)
        #expect(songs.count == 1)
        #expect(song.stems == nil)
        #expect(song.isPlayable == false)
    }

    @Test func workInProgressAndHiddenFoldersAreNotSongs() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        try folder.writeStems(in: ".hidden/Other", fileExtension: "flac")
        try folder.write(at: "Song/.demucs_tmp/htdemucs_ft/drums.wav")
        try folder.write(at: "Song/mixes/.tmp_123/mix.wav")
        try folder.write("notes", at: "README.txt")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(songs.map(\.relativePath) == ["Song"])
        #expect(songs.first?.isPlayable == true)
    }

    @Test func aFolderThatCannotBeOpenedIsSkippedAndNamed() throws {
        // Arrange: a song, and a folder of songs PracticeKit may not open
        let folder = try TemporaryFolder()
        let locked = folder.url.appending(path: "Old/Locked").path(percentEncoded: false)
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: locked)
            } catch {
                Issue.record(error)
            }
            folder.remove()
        }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        try folder.writeStems(in: "Old/Locked/Other", fileExtension: "flac")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)

        // Act
        let scan = try LibraryScanner.scan(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(scan.songs.map(\.relativePath) == ["Song"])
        #expect(scan.unopenedFolders == ["Old/Locked"])
    }

    @Test func everySongOrNoneRefusesALibraryWithAFolderItCantOpen() throws {
        // Arrange: a song, and a folder of songs PracticeKit may not open
        let folder = try TemporaryFolder()
        let locked = folder.url.appending(path: "Old").path(percentEncoded: false)
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: locked)
            } catch {
                Issue.record(error)
            }
            folder.remove()
        }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        try folder.writeStems(in: "Old/Other", fileExtension: "flac")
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
        try folder.writeStems(in: "sub/19 Warning", fileExtension: "flac")
        try folder.write(#"{"bpm": 123.0}"#, at: "sub/19 Warning/info.json")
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
        try folder.writeStems(in: "Song", fileExtension: "flac")
        try folder.write("image", at: "Song/\(file)")

        // Act
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(songs.first?.coverArt?.lastPathComponent == file)
    }

    @Test func aSongWithoutCoverArtHasNone() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")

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
        name: "Harbor Road", relativePath: "Harbor Road",
        folder: URL(filePath: "/Music/PracticeKit/Harbor Road", directoryHint: .isDirectory),
        stems: nil, info: SongInfo(), coverArt: nil)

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
        try folder.writeStems(in: "Song", fileExtension: "flac")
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
