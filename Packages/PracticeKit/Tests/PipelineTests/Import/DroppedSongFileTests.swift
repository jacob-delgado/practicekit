import Foundation
import Pipeline
import Testing
import UniformTypeIdentifiers

/// A song's file dropped on a window, offered as a drag offers it: where
/// it is, as Finder's are, or lent only for the drop, as Mail lends an
/// attachment. One at a time, as removing the copies removes every
/// test's.
@Suite(.serialized)
struct DroppedSongFileTests {
    private static let sound = Data("a song's sound".utf8)

    /// A song's file in a fresh folder of the test's own.
    private static func song() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "DroppedSongFileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let song = folder.appending(path: "Song One.wav")
        try sound.write(to: song)
        return song
    }

    /// The song's file a drop from `provider` gives the window.
    private static func taken(from provider: NSItemProvider) async throws -> DroppedSongFile {
        try await withCheckedThrowingContinuation { taken in
            _ = provider.loadTransferable(type: DroppedSongFile.self) { taken.resume(with: $0) }
        }
    }

    @Test func aFileOpenedWhereItIsIsImportedFromThere() async throws {
        // Arrange
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        let provider = NSItemProvider(contentsOf: song, contentType: .wav, openInPlace: true)

        // Act
        let dropped = try await Self.taken(from: provider)

        // Assert
        #expect(dropped.url.standardizedFileURL == song.standardizedFileURL)
    }

    /// A file lent only for the drop is gone moments after, before Import
    /// reads it, so it is copied, named as it was.
    @Test func aFileLentOnlyForTheDropIsCopiedForImportToRead() async throws {
        // Arrange
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        defer { try? DroppedSongFile.removeCopies() }
        let provider = NSItemProvider(contentsOf: song, contentType: .wav, openInPlace: false)

        // Act: drop it, then wait out the file lent, which goes within
        // moments
        let dropped = try await Self.taken(from: provider)
        try await Task.sleep(for: .milliseconds(500))

        // Assert
        #expect(dropped.url.lastPathComponent == "Song One.wav")
        #expect(FileManager.default.contents(atPath: dropped.url.path) == Self.sound)
    }

    /// The app removes the copies as it quits, as nothing reads them
    /// after; never the song's own file.
    @Test func removingTheCopiesLeavesTheSongsOwnFile() async throws {
        // Arrange
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        let provider = NSItemProvider(contentsOf: song, contentType: .wav, openInPlace: false)
        let dropped = try await Self.taken(from: provider)

        // Act
        try DroppedSongFile.removeCopies()

        // Assert
        #expect(!FileManager.default.fileExists(atPath: dropped.url.path))
        #expect(FileManager.default.fileExists(atPath: song.path))
    }
}
