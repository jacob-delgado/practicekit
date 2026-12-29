import Audio
import Foundation
import Library
import PracticeVocabulary
import Testing

struct LibraryScannerTests {
    @Test func findsTheSongsInTheSongsFolderSortedByTitle() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let warning = try folder.writeSong(title: "19 Warning", tempo: SongTempo(foundBPM: 123))
        let sweet = try folder.writeSong(title: "02 Sweet Disposition")

        // Act
        let songs = try folder.songs()

        // Assert
        #expect(songs.map(\.name) == ["02 Sweet Disposition", "19 Warning"])
        #expect(songs.map(\.id) == [sweet, warning])
        #expect(songs[1].tempo.bpm == 123.0)
    }

    @Test func aSongWhoseStemsWereDeletedIsListedWithoutStems() throws {
        // Arrange: Storage's Delete Separated Tracks keeps the mixes and info
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song", stems: false)
        try folder.write(at: "\(folder.songPath(id))/mixes/Song - drums only.m4a")

        // Act
        let songs = try folder.songs()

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
        let scan = try LibraryScanner.scan(in: folder.library)

        // Assert
        #expect(scan.folders.map(\.id) == [id])
        #expect(scan.songs(knowing: folder.facts).first?.isPlayable == true)
    }

    /// The gain the tracks were stored at is read from their tags, so a
    /// song found again with no record of it plays as loud as before.
    @Test func aSongPlaysTheTracksTheJournalNamesAtTheGainTheirTagsKeep() throws {
        // Arrange: other whole tracks, and tracks half made, beside the
        // song's own
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song", storedGain: Decibels(-2.5))
        try folder.writeTracks(
            in: "\(folder.songPath(id))/stems-\(UUID().uuidString)", storedGain: Decibels(-1))
        try folder.write(at: "\(folder.songPath(id))/stems-\(UUID().uuidString)/drums.flac")
        let named = try #require(folder.facts[id]).stemsID

        // Act
        let songs = try folder.songs()

        // Assert
        let stems = try #require(songs.first?.stems)
        #expect(
            stems.url(for: .vocals).deletingLastPathComponent().lastPathComponent
                == "stems-\(named.uuidString)")
        #expect(stems.storedGain == Decibels(-2.5))
    }

    /// Tracks whose drums can't be read are listed whole, keeping no
    /// gain, for opening them to say they can't be read, never hidden as
    /// if deleted.
    @Test func tracksWhoseDrumsCantBeReadAreListedKeepingNoGain() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song", storedGain: Decibels(-2.5))
        let stemsID = try #require(folder.facts[id]).stemsID
        try folder.write(
            "not audio", at: "\(folder.songPath(id))/stems-\(stemsID.uuidString)/drums.flac")

        // Act
        let songs = try folder.songs()

        // Assert
        let song = try #require(songs.first)
        #expect(song.isPlayable)
        #expect(song.stems?.storedGain == nil)
    }

    /// Tracks whose drums' gain tag isn't a gain are listed keeping none,
    /// as an earlier PracticeKit's are, and found with their gain
    /// unreadable, for the notice to say why they may play quieter.
    @Test func tracksWhoseGainTagIsntAGainAreFoundWithTheirGainUnreadable() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song", storedGain: Decibels(-2.5))
        let stemsID = try #require(folder.facts[id]).stemsID
        let drums = folder.url.appending(
            path: "\(folder.songPath(id))/stems-\(stemsID.uuidString)/drums.flac")
        try FLACComments.set("PRACTICEKIT_STORED_GAIN", to: "loud", in: drums)

        // Act
        let scan = try LibraryScanner.scan(in: folder.library)

        // Assert
        let found = try #require(scan.folders.first)
        #expect(found.completeStems[stemsID]?.storedGain == nil)
        #expect(found.unreadableGains == [stemsID])
    }

    /// Drums that can't be read now, as a drive that hiccups or a
    /// permission leaves them, aren't drums PracticeKit didn't write: the
    /// song isn't listed at no gain, playing and exporting quieter, but
    /// left unopened, as a folder that can't be read is.
    @Test func tracksWhoseDrumsCantBeOpenedLeaveTheSongUnopened() throws {
        // Arrange: a song, and one whose drums may not be read
        let folder = try TemporaryFolder()
        let open = try folder.writeSong(title: "Song", storedGain: Decibels(-2.5))
        let closed = try folder.writeSong(title: "Other", storedGain: Decibels(-2.5))
        let stemsID = try #require(folder.facts[closed]).stemsID
        let drums = folder.url.appending(
            path: "\(folder.songPath(closed))/stems-\(stemsID.uuidString)/drums.flac"
        ).path(percentEncoded: false)
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o644], ofItemAtPath: drums)
            } catch {
                Issue.record(error)
            }
            folder.remove()
        }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: drums)

        // Act
        let scan = try LibraryScanner.scan(in: LibraryLocation(folder: folder.url))

        // Assert
        #expect(scan.songs(knowing: folder.facts).map(\.id) == [open])
        #expect(scan.unopenedFolders == [folder.songPath(closed)])
    }

    @Test func aSongWhoseNamedTracksAreGoneHasNoneThoughOthersAreThere() throws {
        // Arrange: whole tracks the journal doesn't name
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song", stems: false)
        try folder.writeStems(
            in: "\(folder.songPath(id))/stems-\(UUID().uuidString)", fileExtension: "flac")

        // Act
        let songs = try folder.songs()

        // Assert
        #expect(songs.map(\.id) == [id])
        #expect(songs.first?.stems == nil)
    }

    @Test func aFolderTheJournalDoesntKnowIsFoundButNotListed() throws {
        // Arrange: a song's folder from another journal
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let stranger = SongID()
        try folder.writeStems(
            in: "\(folder.songPath(stranger))/stems-\(UUID().uuidString)", fileExtension: "flac")

        // Act
        let scan = try LibraryScanner.scan(in: folder.library)

        // Assert
        #expect(scan.ids == [stranger])
        #expect(scan.songs(knowing: folder.facts) == [])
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
        #expect(scan.songs(knowing: folder.facts).map(\.id) == [open])
        #expect(scan.unopenedFolders == [folder.songPath(closed)])
    }

    /// A reply names its songs by their IDs, so taking one in lists the
    /// songs' folders and opens none of them, nor any song's tracks, which
    /// would read every drums file on a drive that may be slow.
    @Test func songsForAReplyAreListedWithoutOpeningOne() async throws {
        // Arrange: a song, and one whose folder PracticeKit may not open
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
        let ids = try await LibraryScanner.songIDs(in: folder.library)

        // Assert
        #expect(ids == [open, closed])
    }

    @Test func aScanInTheBackgroundFindsWhatAScanAtOnceDoes() async throws {
        // Arrange: a song, as a window lists it
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeSong()
        let location = LibraryLocation(folder: folder.url)

        // Act
        let scan = try await LibraryScanner.scanInBackground(in: location)

        // Assert
        #expect(scan == (try LibraryScanner.scan(in: location)))
        #expect(scan.folders.count == 1)
    }

    @Test func aLibraryThatDoesNotExistYetIsEmpty() throws {
        // Arrange: before the first import
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let missing = LibraryLocation(folder: folder.url.appending(path: "Nothing Here"))

        // Act
        let scan = try LibraryScanner.scan(in: missing)

        // Assert
        #expect(scan.folders.isEmpty)
    }

    @Test(arguments: ["cover.jpg", "cover.png"])
    func aSongCarriesTheCoverArtSavedBesideIt(file: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        try folder.write("image", at: "\(folder.songPath(id))/\(file)")

        // Act
        let songs = try folder.songs()

        // Assert
        #expect(songs.first?.coverArt?.url.lastPathComponent == file)
    }

    /// A cover saved again over the old, under its name, is told apart
    /// from it, so a view drawing the cover draws the new one.
    @Test func aCoverSavedAgainIsToldApartFromTheOld() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        let cover = "\(folder.songPath(id))/cover.png"
        try folder.write("image", at: cover)
        let before = try #require(try folder.songs().first?.coverArt)

        // Act
        try folder.write("another image", at: cover)
        let after = try #require(try folder.songs().first?.coverArt)

        // Assert
        #expect(after != before)
    }

    @Test func aSongWithoutCoverArtHasNone() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeSong(title: "Song")

        // Act
        let songs = try folder.songs()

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
        stems: nil,
        facts: SongFacts(
            title: "Harbor Road", artist: nil, album: nil, recordingSeconds: 180,
            recordingTuningSemitones: nil, stemsID: UUID()))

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
