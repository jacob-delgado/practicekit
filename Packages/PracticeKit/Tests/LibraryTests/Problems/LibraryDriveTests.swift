import Foundation
import Library
import Testing

/// Whether the library's drive answers before Quit saves there on the
/// main actor: a drive that hangs would hang the app with it.
struct LibraryDriveTests {
    @Test func aFolderThatAnswersIsSaidToAnswer() async {
        // Arrange
        let folder = FileManager.default.temporaryDirectory

        // Act
        let answers = await LibraryDrive.answers(at: folder)

        // Assert
        #expect(answers)
    }

    /// A drive gone away answers at once, if only to say so: saving there
    /// fails at once too, and is said.
    @Test func aFolderGoneAnswers() async {
        // Arrange
        let gone = URL(filePath: "/Volumes/\(UUID().uuidString)")

        // Act
        let answers = await LibraryDrive.answers(at: gone)

        // Assert
        #expect(answers)
    }

    @Test func aCheckThatHangsIsSaidNotToAnswerInTime() async {
        // Arrange: a check held until the test lets it go, on the thread
        // of its own the check runs on, never the pool's, as a drive's
        // read that hangs blocks one
        // swiftlint:disable:next no_blocking_wait_in_tests
        let held = DispatchSemaphore(value: 0)
        defer { held.signal() }

        // Act
        let answers = await LibraryDrive.answers(within: .milliseconds(100)) { held.wait() }

        // Assert
        #expect(!answers)
    }
}
