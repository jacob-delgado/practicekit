import SwiftParser
import SwiftSyntax

/// A test whose body does not follow the Arrange-Act-Assert shape.
public struct Violation: Equatable, Sendable, CustomStringConvertible {
    /// The file the test is in, as given to ``TestShape/check(source:path:)``.
    public let path: String
    /// The line of the test's `func` keyword.
    public let line: Int
    /// The test function's name.
    public let test: String
    /// What is wrong with it.
    public let problem: String

    /// `path:line: test name: problem`, the form editors and CI annotate.
    public var description: String { "\(path):\(line): test \(test) \(problem)" }
}

/// Checks that every test marks its parts with `// Arrange`, `// Act` and
/// `// Assert` comments in order, as CLAUDE.md asks.
public enum TestShape {
    /// Checks the tests in one Swift source file.
    ///
    /// A test is a function annotated `@Test` (Swift Testing) or an XCTest method
    /// whose name starts with `test` and that takes no parameters.
    public static func check(source: String, path: String) -> [Violation] {
        let tree = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: path, tree: tree)
        let finder = TestFinder(viewMode: .sourceAccurate)
        finder.walk(tree)
        return finder.tests.flatMap { function in
            violations(of: function, path: path, converter: converter)
        }
    }

    private static func violations(
        of function: FunctionDeclSyntax, path: String, converter: SourceLocationConverter
    ) -> [Violation] {
        let markers = markers(in: function, converter: converter)
        let line = function.funcKeyword.startLocation(converter: converter).line
        return ShapeRules.problems(in: markers).map {
            Violation(path: path, line: line, test: function.name.text, problem: $0)
        }
    }

    private static func markers(
        in function: FunctionDeclSyntax, converter: SourceLocationConverter
    ) -> [Marker] {
        guard let body = function.body else { return [] }
        return body.tokens(viewMode: .sourceAccurate).flatMap { token in
            commentMarkers(before: token, converter: converter)
        }
    }

    private static func commentMarkers(
        before token: TokenSyntax, converter: SourceLocationConverter
    ) -> [Marker] {
        var offset = token.position
        var found: [Marker] = []
        for piece in token.leadingTrivia {
            if case .lineComment(let text) = piece {
                let line = converter.location(for: offset).line
                if let marker = Marker(comment: text, line: line) { found.append(marker) }
            }
            offset += piece.sourceLength
        }
        return found
    }
}

/// Collects the test functions in a syntax tree.
private final class TestFinder: SyntaxVisitor {
    private(set) var tests: [FunctionDeclSyntax] = []

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        if isSwiftTestingTest(node) || isXCTestMethod(node) { tests.append(node) }
        return .skipChildren
    }

    private func isSwiftTestingTest(_ node: FunctionDeclSyntax) -> Bool {
        node.attributes.contains { element in
            guard case .attribute(let attribute) = element else { return false }
            return attribute.attributeName.trimmedDescription == "Test"
        }
    }

    private func isXCTestMethod(_ node: FunctionDeclSyntax) -> Bool {
        node.name.text.hasPrefix("test") && node.signature.parameterClause.parameters.isEmpty
    }
}
