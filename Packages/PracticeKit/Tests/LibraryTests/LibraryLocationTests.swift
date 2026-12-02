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
}
