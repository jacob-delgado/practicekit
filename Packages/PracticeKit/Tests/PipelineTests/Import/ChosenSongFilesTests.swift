import Foundation
import Pipeline
import Testing

/// What the Open panel's answer gives to import: the files chosen, or a
/// sentence when it couldn't open them, never nothing said.
struct ChosenSongFilesTests {
    @Test func filesChosenAreTakenInTheirOrder() {
        // Arrange
        let files = ["/Songs/B.mp3", "/Songs/A.m4a"].map { URL(filePath: $0) }

        // Act
        let taken = ChosenSongFiles.taken(.success(files))

        // Assert
        #expect(taken.files == files)
        #expect(taken.sentence == nil)
    }

    /// Said in an alert whose Choose Again… opens the panel again, as
    /// the sentence asks.
    @Test func aPanelThatFailsIsSaidWithWhatToDo() {
        // Arrange
        let failure = CocoaError(.fileReadNoPermission)

        // Act
        let taken = ChosenSongFiles.taken(.failure(failure))

        // Assert
        #expect(taken.files.isEmpty)
        #expect(
            taken.sentence
                == "The files you chose couldn't be opened. Choose them again, or drag them onto this window."
        )
    }
}
