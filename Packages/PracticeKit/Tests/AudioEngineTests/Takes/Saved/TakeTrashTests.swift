import AudioEngine
import Foundation
import Library
import Testing

/// A take's Delete moves its recording to the Trash, never the Mac's
/// here, and Edit › Undo puts it back where it was.
struct TakeTrashTests {
    private static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "TakeTrash-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static let tone = (0..<4_410).map { Float(0.5 * sin(Double($0) / 10)) }
    private static let sam = UUID()

    /// Where Sam's `take` of `song` keeps its sound.
    private static func sound(of take: Take, in song: URL) -> URL {
        TakeFiles.sound(of: take.id, recordedBy: sam, in: song)
    }

    /// The takes' sounds in Sam's folder of `song`.
    private static func sounds(in song: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(
            atPath: TakeFiles.folder(recordedBy: sam, in: song).path(percentEncoded: false))
    }

    /// A Trash for the test, never the Mac's: it moves an item into `bin`.
    private static func trash(into bin: URL) -> (URL) throws -> URL {
        { item in
            let trashed = bin.appending(path: item.lastPathComponent)
            try FileManager.default.moveItem(at: item, to: trashed)
            return trashed
        }
    }

    @Test func aDeletedTakesSoundGoesToTheTrashAndComesBackFromIt() throws {
        // Arrange
        let (song, bin) = (try Self.folder(), try Self.folder())
        defer {
            try? FileManager.default.removeItem(at: song)
            try? FileManager.default.removeItem(at: bin)
        }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Act: delete
        let trashed = try #require(
            try TakeFiles.trash(take.id, recordedBy: Self.sam, in: song, by: Self.trash(into: bin)))

        // Assert: in the Trash, gone from the song
        #expect(try Self.sounds(in: song).isEmpty)
        #expect(FileManager.default.fileExists(atPath: trashed.path(percentEncoded: false)))

        // Act: put back, as Edit › Undo does
        let cameBack = try TakeFiles.putBack(trashed, as: take.id, recordedBy: Self.sam, in: song)

        // Assert: where it was, playing again
        #expect(cameBack)
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
        #expect(!FileManager.default.fileExists(atPath: trashed.path(percentEncoded: false)))
    }

    @Test func aTakePutBackAfterItsFoldersWentMakesThemAgain() throws {
        // Arrange: the take in the Trash, and its person's folder gone
        let (song, bin) = (try Self.folder(), try Self.folder())
        defer {
            try? FileManager.default.removeItem(at: song)
            try? FileManager.default.removeItem(at: bin)
        }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        let trashed = try #require(
            try TakeFiles.trash(take.id, recordedBy: Self.sam, in: song, by: Self.trash(into: bin)))
        try FileManager.default.removeItem(at: song.appending(path: "takes"))

        // Act
        let cameBack = try TakeFiles.putBack(trashed, as: take.id, recordedBy: Self.sam, in: song)

        // Assert
        #expect(cameBack)
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
    }

    /// Finder's Put Back returned the recording before Edit › Undo: it is
    /// back where it was, so it counts as put back, for the take to stay
    /// listed, never its row taken out over a recording that is there.
    @Test func aTakeFinderPutBackFirstCountsAsPutBack() throws {
        // Arrange: deleted, then put back by Finder
        let (song, bin) = (try Self.folder(), try Self.folder())
        defer {
            try? FileManager.default.removeItem(at: song)
            try? FileManager.default.removeItem(at: bin)
        }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        let trashed = try #require(
            try TakeFiles.trash(take.id, recordedBy: Self.sam, in: song, by: Self.trash(into: bin)))
        try FileManager.default.moveItem(at: trashed, to: Self.sound(of: take, in: song))

        // Act
        let cameBack = try TakeFiles.putBack(trashed, as: take.id, recordedBy: Self.sam, in: song)

        // Assert
        #expect(cameBack)
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
    }

    /// The Trash emptied meanwhile: nothing comes back, and it says so,
    /// for the take not to be listed again, missing for good.
    @Test func aTakeWhoseSoundLeftTheTrashSaysNothingCameBack() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        let emptied = song.appending(path: "Trash/\(take.id.uuidString).flac")

        // Act
        let cameBack = try TakeFiles.putBack(emptied, as: take.id, recordedBy: Self.sam, in: song)

        // Assert
        #expect(!cameBack)
        #expect(try Self.sounds(in: song).isEmpty)
    }

    @Test func aTakeWhoseSoundCantBeMovedToTheTrashSaysSo() throws {
        // Arrange: the takes folder can't be changed
        let (song, bin) = (try Self.folder(), try Self.folder())
        let takes = TakeFiles.folder(recordedBy: Self.sam, in: song).path(percentEncoded: false)
        let takesFolder = song.appending(path: "takes", directoryHint: .isDirectory)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: takes)
            try? FileManager.default.removeItem(at: song)
            try? FileManager.default.removeItem(at: bin)
        }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: takes)

        // Act
        #expect(throws: LibraryProblems.TakeFolderFailure.notAllowed(folder: takesFolder)) {
            try TakeFiles.trash(take.id, recordedBy: Self.sam, in: song, by: Self.trash(into: bin))
        }

        // Assert: its sound is kept, for its row to stay
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
    }

    /// A recording gone already, its song's folder there, counts as
    /// deleted, with nothing to trash.
    @Test func aTakeWhoseSoundIsGoneIsDeletedWithNothingToTrash() throws {
        // Arrange
        let (song, bin) = (try Self.folder(), try Self.folder())
        defer {
            try? FileManager.default.removeItem(at: song)
            try? FileManager.default.removeItem(at: bin)
        }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try FileManager.default.removeItem(at: Self.sound(of: take, in: song))

        // Act
        let trashed = try TakeFiles.trash(
            take.id, recordedBy: Self.sam, in: song, by: Self.trash(into: bin))

        // Assert
        #expect(trashed == nil)
    }

    /// What goes, as a song's folder moved in Finder takes it, or a
    /// drive disconnected takes the library's songs with it: the song's
    /// folder, or the library's folder of songs it was in.
    enum Gone: Sendable {
        case songFolder, songs
    }

    /// A song's folder in a library's songs folder of its own, for a test
    /// to take either away: the library's folder, then the song's.
    private static func songInALibrary() throws -> (library: URL, song: URL) {
        let library = try Self.folder()
        let song = library.appending(
            path: "Songs/\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        return (library, song)
    }

    /// Takes `gone` away from the library `library` holding `song`.
    private static func take(_ gone: Gone, from library: URL, holding song: URL) throws {
        let folder = gone == .songFolder ? song : library.appending(path: "Songs")
        try FileManager.default.removeItem(at: folder)
    }

    /// A take whose song's folder is gone, as its drive is, isn't missing
    /// its recording: the recording may come back with the folder, so its
    /// Delete says what to do, never counts it deleted and leaves the
    /// recording unlisted.
    @Test(arguments: [
        (Gone.songFolder, LibraryProblems.TakeFolderFailure.songFolderGone),
        (Gone.songs, .libraryGone),
    ])
    func aTakeWhoseSongsFolderIsGoneIsntTrashed(
        _ gone: Gone, saying failure: LibraryProblems.TakeFolderFailure
    ) throws {
        // Arrange
        let ((library, song), bin) = (try Self.songInALibrary(), try Self.folder())
        defer {
            try? FileManager.default.removeItem(at: library)
            try? FileManager.default.removeItem(at: bin)
        }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try Self.take(gone, from: library, holding: song)

        // Act & Assert
        #expect(throws: failure) {
            try TakeFiles.trash(take.id, recordedBy: Self.sam, in: song, by: Self.trash(into: bin))
        }
    }

    /// The same on a drive with no Trash: a take whose song's folder is
    /// gone isn't deleted for good unseen.
    @Test(arguments: [
        (Gone.songFolder, LibraryProblems.TakeFolderFailure.songFolderGone),
        (Gone.songs, .libraryGone),
    ])
    func aTakeWhoseSongsFolderIsGoneIsntDeletedForGood(
        _ gone: Gone, saying failure: LibraryProblems.TakeFolderFailure
    ) throws {
        // Arrange
        let (library, song) = try Self.songInALibrary()
        defer { try? FileManager.default.removeItem(at: library) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try Self.take(gone, from: library, holding: song)

        // Act & Assert
        #expect(throws: failure) {
            try TakeFiles.delete(take.id, recordedBy: Self.sam, in: song)
        }
    }

    /// A drive with no Trash, as a network drive may be, refuses the
    /// move as a feature it lacks: said as such, for the app to offer to
    /// delete the recording for good, never as a full disk.
    @Test func aTakeOnADriveWithNoTrashSaysSo() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Act & Assert
        #expect(throws: LibraryProblems.TakeFolderFailure.noTrash) {
            try TakeFiles.trash(take.id, recordedBy: Self.sam, in: song) { _ in
                throw CocoaError(.featureUnsupported)
            }
        }
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
    }

    @Test func aTakeDeletedForGoodLeavesNothing() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Act
        try TakeFiles.delete(take.id, recordedBy: Self.sam, in: song)

        // Assert
        #expect(try Self.sounds(in: song).isEmpty)
    }

    /// One that can't be deleted says which folder to unlock.
    @Test func aTakeThatCantBeDeletedForGoodSaysWhy() throws {
        // Arrange: the takes folder can't be changed
        let song = try Self.folder()
        let takes = TakeFiles.folder(recordedBy: Self.sam, in: song).path(percentEncoded: false)
        let takesFolder = song.appending(path: "takes", directoryHint: .isDirectory)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: takes)
            try? FileManager.default.removeItem(at: song)
        }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: takes)

        // Act & Assert
        #expect(throws: LibraryProblems.TakeFolderFailure.notAllowed(folder: takesFolder)) {
            try TakeFiles.delete(take.id, recordedBy: Self.sam, in: song)
        }
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
    }

    /// A recording gone already, its song's folder there, counts as
    /// deleted.
    @Test func aTakeWhoseSoundIsGoneIsDeletedForGoodAllTheSame() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)

        // Act & Assert
        #expect(throws: Never.self) {
            try TakeFiles.delete(take.id, recordedBy: Self.sam, in: song)
        }
    }
}
