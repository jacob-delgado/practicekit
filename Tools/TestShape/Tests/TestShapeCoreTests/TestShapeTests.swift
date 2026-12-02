import TestShapeCore
import Testing

struct TestShapeTests {
    private func problems(_ body: String) -> [String] {
        let source = "import Testing\n@Test func sample() {\n\(body)\n}\n"
        return TestShape.check(source: source, path: "Sample.swift").map(\.problem)
    }

    @Test func acceptsArrangeActAssert() {
        // Arrange
        let body = "// Arrange\nlet x = 1\n// Act\nlet y = x + 1\n// Assert\n#expect(y == 2)"

        // Act
        let found = problems(body)

        // Assert
        #expect(found.isEmpty)
    }

    @Test func acceptsActAndAssertWithoutArrange() {
        // Arrange
        let body = "// Act & Assert\n#expect(1 + 1 == 2)"

        // Act
        let found = problems(body)

        // Assert
        #expect(found.isEmpty)
    }

    @Test func acceptsLabeledStepsInAFlow() {
        // Arrange
        let body = """
            // Arrange
            var open = false
            // Act: open the preview
            open = true
            // Assert: it is shown
            #expect(open)
            // Act: close it
            open = false
            // Assert: it is gone
            #expect(!open)
            """

        // Act
        let found = problems(body)

        // Assert
        #expect(found.isEmpty)
    }

    @Test func refusesATestWithoutMarkers() {
        // Arrange
        let body = "#expect(true)"

        // Act
        let found = problems(body)

        // Assert
        #expect(found == ["has no // Arrange, // Act, // Assert markers"])
    }

    @Test func refusesATestWithoutAnAssert() {
        // Arrange
        let body = "// Arrange\nlet x = 1\n// Act\n_ = x"

        // Act
        let found = problems(body)

        // Assert
        #expect(found == ["has no // Assert (or // Act & Assert) marker"])
    }

    @Test func refusesAssertBeforeAct() {
        // Arrange
        let body = "// Assert\n#expect(true)\n// Act\n_ = 1"

        // Act
        let found = problems(body)

        // Assert
        #expect(found == ["has // Assert on line 3 before any // Act"])
    }

    @Test func refusesArrangeAfterAct() {
        // Arrange
        let body = "// Act\nlet x = 1\n// Arrange\n_ = x\n// Assert\n#expect(true)"

        // Act
        let found = problems(body)

        // Assert
        #expect(found == ["has // Arrange on line 5 after another marker"])
    }

    @Test func refusesTwoUnlabeledActs() {
        // Arrange
        let body = "// Act\n_ = 1\n// Act\n_ = 2\n// Assert\n#expect(true)"

        // Act
        let found = problems(body)

        // Assert
        #expect(found == ["has 2 unlabeled // Act markers; split the test or label each step"])
    }

    @Test func checksXCTestMethodsAndReportsTheirLine() {
        // Arrange
        let source = """
            import XCTest
            final class SampleTests: XCTestCase {
                func testNothing() {
                    XCTAssertTrue(true)
                }
                func helper(value: Int) {}
            }
            """

        // Act
        let found = TestShape.check(source: source, path: "SampleTests.swift")

        // Assert
        #expect(
            found.map(\.description) == [
                "SampleTests.swift:3: test testNothing has no // Arrange, // Act, // Assert markers"
            ])
    }

    @Test func ignoresFunctionsThatAreNotTests() {
        // Arrange
        let source = "func helper() { _ = 1 }\nfunc testable(x: Int) {}\n"

        // Act
        let found = TestShape.check(source: source, path: "Helpers.swift")

        // Assert
        #expect(found.isEmpty)
    }
}
