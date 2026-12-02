/// The ordering rules a test's markers must follow.
///
/// - A test names its parts: at least one `Assert` or `Act & Assert`.
/// - `Arrange` comes first, at most once.
/// - Every `Assert` follows an `Act`.
/// - One unlabeled `Act` per test. A flow whose intermediate states are the
///   contract labels every step instead (`// Act: open`, `// Assert: shown`).
enum ShapeRules {
    static func problems(in markers: [Marker]) -> [String] {
        guard !markers.isEmpty else {
            return ["has no // Arrange, // Act, // Assert markers"]
        }
        return [
            hasAssert(markers), arrangeFirstOnce(markers), assertFollowsAct(markers),
            oneUnlabeledAct(markers),
        ].compactMap { $0 }
    }

    private static func hasAssert(_ markers: [Marker]) -> String? {
        markers.contains { $0.kind == .assert || $0.kind == .actAndAssert }
            ? nil : "has no // Assert (or // Act & Assert) marker"
    }

    private static func arrangeFirstOnce(_ markers: [Marker]) -> String? {
        let arranges = markers.indices.filter { markers[$0].kind == .arrange }
        if arranges.count > 1 { return "has more than one // Arrange" }
        if let index = arranges.first, index != 0 {
            return "has // Arrange on line \(markers[index].line) after another marker"
        }
        return nil
    }

    private static func assertFollowsAct(_ markers: [Marker]) -> String? {
        var seenAct = false
        for marker in markers {
            switch marker.kind {
            case .act, .actAndAssert: seenAct = true
            case .assert where !seenAct:
                return "has // Assert on line \(marker.line) before any // Act"
            case .assert, .arrange: continue
            }
        }
        return nil
    }

    private static func oneUnlabeledAct(_ markers: [Marker]) -> String? {
        let unlabeled = markers.filter { $0.kind == .act && !$0.isLabeled }
        return unlabeled.count > 1
            ? "has \(unlabeled.count) unlabeled // Act markers; split the test or label each step"
            : nil
    }
}
