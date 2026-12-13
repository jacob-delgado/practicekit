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

    /// Whether the element stays away until `moment`, the time it would
    /// have come by: looked for at once, then about ten times a second.
    @MainActor
    func staysAway(until moment: Date) -> Bool {
        !eventually(within: moment.timeIntervalSinceNow) { exists }
    }

    /// Whether the element exists and `predicate` holds of it, or both come
    /// to within `timeout` seconds. Existence is checked first: reading a
    /// property of an element that isn't there fails the test.
    @MainActor
    func satisfies(_ predicate: NSPredicate, within timeout: TimeInterval) -> Bool {
        eventually(within: timeout) { exists && predicate.evaluate(with: self) }
    }
}

/// Whichever of `one` and `other` exists first, waiting up to `timeout`
/// seconds for either; `other` if neither comes. For a control the system
/// makes one kind of element on one Mac and another on the next, or a
/// screen that may show either.
@MainActor
func firstToAppear(
    _ one: XCUIElement, or other: XCUIElement, within timeout: TimeInterval
) -> XCUIElement {
    _ = eventually(within: timeout) { one.exists || other.exists }
    return one.exists ? one : other
}

extension XCUIElement {
    /// Waits for the key the player finds in the song it shows, a moment
    /// after the song loads. The line that says it pushes the controls
    /// below it down a line, so a control clicked before it shows is
    /// missed: XCTest clicks where the control was.
    @MainActor
    func waitForTheSongsKey() {
        let found = staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Probably ' OR value BEGINSWITH 'Probably '"))
        XCTAssertTrue(found.firstMatch.appears(within: 10), "the song's key found")
    }
}
