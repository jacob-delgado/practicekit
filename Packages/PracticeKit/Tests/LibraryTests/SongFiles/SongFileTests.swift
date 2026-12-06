import Foundation
import Library
import Testing

struct SongFileTests {
    private struct Saved: Codable, Equatable {
        let name: String
    }

    private static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "SongFile-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    @Test func aFileNeverSavedReadsAsNothing() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }

        // Act
        let read = try SongFile.read(Saved.self, from: song.appending(path: "sections.json"))

        // Assert
        #expect(read == nil)
    }

    @Test func aSavedFileReadsAsWhatWasSaved() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let file = song.appending(path: "sections.json")
        try JSONEncoder().encode(Saved(name: "Verse")).write(to: file)

        // Act
        let read = try SongFile.read(Saved.self, from: file)

        // Assert
        #expect(read == Saved(name: "Verse"))
    }

    @Test func aDamagedFileIsSetAsideNeverToBeSavedOver() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let file = song.appending(path: "sections.json")
        try Data("not what was saved".utf8).write(to: file)

        // Act
        #expect(throws: SongFile.Failure.damaged(setAside: "sections.damaged.json")) {
            try SongFile.read(Saved.self, from: file)
        }

        // Assert
        #expect(!Self.exists(file))
        #expect(
            try String(contentsOf: song.appending(path: "sections.damaged.json"), encoding: .utf8)
                == "not what was saved")
    }

    @Test func aSecondDamagedFileIsSetAsideBesideTheFirst() throws {
        // Arrange: one set aside already
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let file = song.appending(path: "sections.json")
        try Data("first".utf8).write(to: song.appending(path: "sections.damaged.json"))
        try Data("second".utf8).write(to: file)

        // Act
        #expect(throws: SongFile.Failure.damaged(setAside: "sections.damaged 2.json")) {
            try SongFile.read(Saved.self, from: file)
        }

        // Assert
        #expect(
            try String(contentsOf: song.appending(path: "sections.damaged.json"), encoding: .utf8)
                == "first")
    }

    @Test func aFileThatCantBeReadIsLeftToTryAgain() throws {
        // Arrange: a folder stands where the file would be
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let file = song.appending(path: "sections.json")
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)

        // Act
        #expect(throws: SongFile.Failure.unreadable) {
            try SongFile.read(Saved.self, from: file)
        }

        // Assert
        #expect(Self.exists(file))
        #expect(!Self.exists(song.appending(path: "sections.damaged.json")))
    }

    @Test func textThatIsntTextIsSetAsideToo() throws {
        // Arrange: bytes that are no UTF-8 text
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let file = song.appending(path: "lyrics.lrc")
        try Data([0xFF, 0xFE, 0xFD]).write(to: file)

        // Act & Assert
        #expect(throws: SongFile.Failure.damaged(setAside: "lyrics.damaged.lrc")) {
            try SongFile.readText(from: file)
        }
    }

    @Test func aPeekReadsWhatWasSavedAndLeavesADamagedFileAlone() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let saved = song.appending(path: "key.json")
        let damaged = song.appending(path: "sections.json")
        try JSONEncoder().encode(Saved(name: "G")).write(to: saved)
        try Data("not what was saved".utf8).write(to: damaged)

        // Act
        let read = SongFile.peek(Saved.self, from: saved)
        let notRead = SongFile.peek(Saved.self, from: damaged)

        // Assert: the song's own screen sets it aside and says so
        #expect(read == Saved(name: "G"))
        #expect(notRead == nil)
        #expect(Self.exists(damaged))
    }
}
