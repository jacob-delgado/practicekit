/// One `// Arrange`, `// Act`, `// Assert` or `// Act & Assert` comment in a
/// test body. A marker may carry a label after a colon (`// Act: open the
/// preview`), which a multi-step flow uses to name each step.
struct Marker: Equatable {
    enum Kind: Equatable {
        case arrange, act, assert, actAndAssert
    }

    let kind: Kind
    let isLabeled: Bool
    let line: Int

    /// Parses a line comment's text, or returns nil when it is not a marker.
    init?(comment: String, line: Int) {
        let text = comment.drop { $0 == "/" }.trimmingPrefix(" ")
        let (head, labeled) = Self.splitLabel(String(text))
        guard let kind = Self.kinds[head] else { return nil }
        self.kind = kind
        self.isLabeled = labeled
        self.line = line
    }

    private static let kinds: [String: Kind] = [
        "Arrange": .arrange, "Act": .act, "Assert": .assert, "Act & Assert": .actAndAssert,
    ]

    private static func splitLabel(_ text: String) -> (head: String, labeled: Bool) {
        guard let colon = text.firstIndex(of: ":") else { return (text, false) }
        let label = text[text.index(after: colon)...].trimmingPrefix(" ")
        return (String(text[..<colon]), !label.isEmpty)
    }
}
