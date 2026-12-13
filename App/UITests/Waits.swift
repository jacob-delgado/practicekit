import XCTest

/// Whether `condition` holds now, or comes to within `timeout` seconds.
///
/// It looks at once, then about ten times a second. XCTest's own waits
/// (`waitForExistence`, a predicate expectation) look first a whole second
/// after they start, and nearly every wait finds what it waits for at its
/// first look: that second was a third of the suite's time. The run loop
/// runs between looks, as it does in XCTest's waits.
@MainActor
func eventually(within timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
    let deadline = Date.now.addingTimeInterval(timeout)
    while !condition() {
        let now = Date.now
        if now >= deadline { return false }
        RunLoop.current.run(until: min(now.addingTimeInterval(0.1), deadline))
    }
    return true
}

extension XCUIElement {
    /// Whether the element exists, or comes to within `timeout` seconds.
    @MainActor
    func appears(within timeout: TimeInterval) -> Bool {
        eventually(within: timeout) { exists }
    }

    /// Whether the element is gone, or goes within `timeout` seconds.
    @MainActor
    func disappears(within timeout: TimeInterval) -> Bool {
        eventually(within: timeout) { !exists }
    }

    /// Whether the element exists and `predicate` holds of it, or both come
    /// to within `timeout` seconds. Existence is checked first: reading a
    /// property of an element that isn't there fails the test.
    @MainActor
    func satisfies(_ predicate: NSPredicate, within timeout: TimeInterval) -> Bool {
        eventually(within: timeout) { exists && predicate.evaluate(with: self) }
    }
}
