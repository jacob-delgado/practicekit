import Foundation
import PracticeVocabulary
import Testing

struct SongIDTests {
    @Test func aSongsFolderIsNamedForItsID() throws {
        // Arrange
        let uuid = try #require(UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F"))

        // Act
        let name = SongID(uuid).folderName

        // Assert
        #expect(name == "E621E1F8-C36C-495A-93FC-0C247A3E6E5F")
    }

    @Test func aFolderNamedForAnIDHoldsThatSong() throws {
        // Arrange
        let id = SongID()

        // Act
        let read = SongID(folderName: id.folderName)

        // Assert
        #expect(read == id)
    }

    @Test(arguments: [
        "e621e1f8-c36c-495a-93fc-0c247a3e6e5f",
        "Harbor Road",
        "E621E1F8-C36C-495A-93FC-0C247A3E6E5F copy",
        "",
    ])
    func onlyAnIDsOwnSpellingNamesASong(name: String) {
        // Arrange: a second spelling of an ID, a person's name, a Finder copy

        // Act
        let read = SongID(folderName: name)

        // Assert
        #expect(read == nil)
    }
}
