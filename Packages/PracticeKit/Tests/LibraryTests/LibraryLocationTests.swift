import Foundation
import Library
import Testing

struct LibraryLocationTests {
    @Test func standardLibraryLivesInPracticeKitUnderMusic() {
        // Arrange
        let music = URL(filePath: "/Users/someone/Music", directoryHint: .isDirectory)

        // Act
        let location = LibraryLocation.standard(musicFolder: music)

        // Assert
        #expect(location.folder.path(percentEncoded: false) == "/Users/someone/Music/PracticeKit/")
    }

    @Test func aDebugBuildsLibraryIsItsOwn() {
        // Arrange: a build being worked on, beside the person's own
        let music = URL(filePath: "/Users/someone/Music", directoryHint: .isDirectory)

        // Act
        let location = LibraryLocation.standard(musicFolder: music, build: .debug)

        // Assert: never the person's songs
        #expect(
            location.folder.path(percentEncoded: false)
                == "/Users/someone/Music/PracticeKit Debug/")
    }

    @Test func explicitFolderIsStandardized() {
        // Arrange
        let messy = URL(filePath: "/Volumes/Audio/./Songs/../Practice", directoryHint: .isDirectory)

        // Act
        let location = LibraryLocation(folder: messy)

        // Assert
        #expect(location.folder.path(percentEncoded: false) == "/Volumes/Audio/Practice/")
    }

    @Test func prepareCreatesMissingFolder() throws {
        // Arrange
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let location = LibraryLocation.standard(musicFolder: root)

        // Act
        try location.prepare()

        // Assert
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(
            atPath: location.folder.path(percentEncoded: false), isDirectory: &isDirectory)
        #expect(exists && isDirectory.boolValue)
    }

    @Test func theSpaceFreeIsMeasuredAboveALibraryNotYetMade() async {
        // Arrange: neither the Music folder nor the library is there yet
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let location = LibraryLocation.standard(musicFolder: root)

        // Act
        let free = await location.freeBytes()

        // Assert
        #expect((free ?? 0) > 0)
    }

    @Test func aLibraryOnTheStartupDiskHasATrash() async throws {
        // Arrange: a library not yet made
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        // Act
        let hasTrash = await LibraryLocation(folder: folder.url.appending(path: "Library"))
            .hasTrash()

        // Assert
        #expect(hasTrash)
    }

    /// Whether another folder is on the library's disk, as the separator's
    /// download counts against the library's free space only there.
    @Test func aFolderIsOnTheLibraryDiskOnlyWhenItIs() async throws {
        // Arrange: a library not made yet, beside a folder that is
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let library = LibraryLocation(folder: folder.url.appending(path: "Library/PracticeKit"))
        let beside = folder.url.appending(path: "Models", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: beside, withIntermediateDirectories: true)

        // Act
        let shares = (
            await library.isOnTheDisk(of: beside),
            await library.isOnTheDisk(of: URL(filePath: "/dev", directoryHint: .isDirectory))
        )

        // Assert: the devices' disk is another
        #expect(shares == (true, false))
    }
}
