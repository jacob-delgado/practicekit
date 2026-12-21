import Foundation
import PracticeVocabulary
import Testing

struct SectionIDTests {
    @Test func aSectionsTextNamesIt() {
        // Arrange
        let id = SectionID()

        // Act
        let read = SectionID(text: id.text)

        // Assert
        #expect(read == id)
    }

    @Test func aSectionsTextInLowerCaseNamesTheSameSection() {
        // Arrange
        let id = SectionID()

        // Act
        let read = SectionID(text: id.text.lowercased())

        // Assert
        #expect(read == id)
    }

    @Test(arguments: ["Chorus", "verse-id", "", "E621E1F8-C36C-495A-93FC-0C247A3E6E5F copy"])
    func textThatNamesNoSectionReadsAsNone(text: String) {
        // Act
        let read = SectionID(text: text)

        // Assert
        #expect(read == nil)
    }

    @Test func aSectionIsWrittenAsItsTextAndReadBack() throws {
        // Arrange
        let id = SectionID()

        // Act
        let written = try JSONEncoder().encode([id])
        let read = try JSONDecoder().decode([SectionID].self, from: written)

        // Assert
        #expect(String(bytes: written, encoding: .utf8) == "[\"\(id.text)\"]")
        #expect(read == [id])
    }

    @Test func textThatNamesNoSectionIsRefusedAsItIsRead() {
        // Arrange
        let written = Data("[\"Chorus\"]".utf8)

        // Act & Assert
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode([SectionID].self, from: written)
        }
    }
}
