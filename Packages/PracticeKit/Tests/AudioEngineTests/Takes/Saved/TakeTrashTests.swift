import AudioEngine
import Foundation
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
        try TakeFiles.putBack(trashed, as: take.id, recordedBy: Self.sam, in: song)

        // Assert: where it was, playing again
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
        try TakeFiles.putBack(trashed, as: take.id, recordedBy: Self.sam, in: song)

        // Assert
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
    }

    /// The Trash emptied meanwhile: the take comes back without its
    /// sound, listed as missing, as a take whose sound isn't found is.
    @Test func aTakeWhoseSoundLeftTheTrashIsPutBackWithout() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        let emptied = song.appending(path: "Trash/\(take.id.uuidString).flac")

        // Act
        try TakeFiles.putBack(emptied, as: take.id, recordedBy: Self.sam, in: song)

        // Assert
        #expect(try Self.sounds(in: song).isEmpty)
    }

    @Test func aTakeWhoseSoundCantBeMovedToTheTrashSaysSo() throws {
        // Arrange: the takes folder can't be changed
        let (song, bin) = (try Self.folder(), try Self.folder())
        let takes = TakeFiles.folder(recordedBy: Self.sam, in: song).path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: takes)
            try? FileManager.default.removeItem(at: song)
            try? FileManager.default.removeItem(at: bin)
        }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: takes)

        // Act
        #expect(throws: (any Error).self) {
            try TakeFiles.trash(take.id, recordedBy: Self.sam, in: song, by: Self.trash(into: bin))
        }

        // Assert: its sound is kept, for its row to stay
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
    }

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
}
