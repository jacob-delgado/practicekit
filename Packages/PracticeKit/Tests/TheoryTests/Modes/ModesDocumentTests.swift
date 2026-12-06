import Foundation
import Testing
import Theory

struct ModesDocumentTests {
    private static let root = URL(filePath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    /// docs/modes.md is what a musician reviews; this keeps it and the
    /// generator equal. Rewrite it with `PRACTICEKIT_WRITE_MODES=1 just test`.
    @Test func theReviewedListMatchesTheGenerator() throws {
        // Arrange
        let file = Self.root.appending(path: "docs/modes.md")

        // Act
        let expected = ModesDocument.markdown
        if ProcessInfo.processInfo.environment["PRACTICEKIT_WRITE_MODES"] != nil {
            try expected.write(to: file, atomically: true, encoding: .utf8)
        }

        // Assert
        #expect(try String(contentsOf: file, encoding: .utf8) == expected)
    }

    /// docs/modes.json is what design mockups read, so a mockup shows what
    /// the app computes.
    @Test func theDesignDataMatchesTheGenerator() throws {
        // Arrange
        let file = Self.root.appending(path: "docs/modes.json")

        // Act
        let expected = try ModesDocument.json()
        if ProcessInfo.processInfo.environment["PRACTICEKIT_WRITE_MODES"] != nil {
            try expected.write(to: file, options: .atomic)
        }

        // Assert
        #expect(try Data(contentsOf: file) == expected)
    }
}
