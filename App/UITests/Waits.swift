import XCTest

/// Whether `condition` holds now, or comes to within `timeout` seconds.
///
/// It looks at once, then ten times a second for a second, then twice a
/// second. XCTest's own waits (`waitForExistence`, a predicate
/// expectation) look first a whole second after they start, and nearly
/// every wait finds what it waits for at its first look: that second was a
/// third of the suite's time. Each look is a read the app answers on its
/// main thread, so a wait still going after a second, for beats found or a
/// clock to pass half a minute, looks less often and leaves the app the
/// time. The run loop runs between looks, as it does in XCTest's waits.
///
/// A wait that times out says, in the test's report, `what` it waited for:
/// the assertion that fails on it says only where.
@MainActor
func eventually(
    within timeout: TimeInterval, for what: @autoclosure () -> String,
    _ condition: () -> Bool
) -> Bool {
    let held = eventually(until: .now + .seconds(timeout), condition)
    if !held { report("Waited \(timeout) s for \(what()); it didn't come") }
    return held
}

/// Puts `missed` in the test's report, where the failure it led to is.
@MainActor
private func report(_ missed: String) {
    XCTContext.runActivity(named: missed) { _ in }
}

/// Whether `condition` holds now, or comes to by `deadline`, on a clock a
/// change of the Mac's time can't move.
@MainActor
private func eventually(until deadline: ContinuousClock.Instant, _ condition: () -> Bool) -> Bool {
    let start = ContinuousClock.now
    while !condition() {
        let now = ContinuousClock.now
        let left = deadline - now
        if left <= .zero { return false }
        let pause: Duration = now - start < .seconds(1) ? .milliseconds(100) : .milliseconds(500)
        RunLoop.current.run(until: .now + min(pause, left).seconds)
    }
    return true
}

extension Duration {
    /// The duration in seconds.
    fileprivate var seconds: TimeInterval {
        TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
    }
}

extension XCUIElement {
    /// Whether the element exists, or comes to within `timeout` seconds.
    @MainActor
    func appears(within timeout: TimeInterval) -> Bool {
        eventually(within: timeout, for: "\(self) to appear") { exists }
    }

    /// Whether the element is gone, or goes within `timeout` seconds.
    @MainActor
    func disappears(within timeout: TimeInterval) -> Bool {
        eventually(within: timeout, for: "\(self) to go") { !exists }
    }

    /// Whether the element stays away for `seconds` from `start`, the time
    /// it would have come by, looked for as `eventually` looks. One of the
    /// two waits meant to run to their end, with `stays(for:)`: for a check
    /// that something doesn't come that only time settles (a minute
    /// stopped, watched until it would have ended). `start` is the moment
    /// the time counts from, an action's, where other waits came between.
    @MainActor
    func staysAway(
        for seconds: TimeInterval, since start: ContinuousClock.Instant = .now
    )
        -> Bool
    {
        let came = eventually(until: start + .seconds(seconds)) { exists }
        if came { report("\(self) came within the \(seconds) s it was to stay away") }
        return !came
    }

    /// Whether the element stays for `seconds`, looked for as `eventually`
    /// looks: for a check that something isn't dropped that only time
    /// settles (a reading the app keeps through a quiet second, then
    /// clears).
    @MainActor
    func stays(for seconds: TimeInterval) -> Bool {
        let went = eventually(until: .now + .seconds(seconds)) { !exists }
        if went { report("\(self) went within the \(seconds) s it was to stay") }
        return !went
    }

    /// Whether `condition` holds of the element all through `seconds` from
    /// `start`, looked at as `eventually` looks: `stays(for:)` and
    /// `staysAway(for:since:)` for a state that reads more than whether
    /// the element exists, such as a hidden sidebar, whose outline stays
    /// in the tree out of reach (`{ !$0.exists || !$0.isHittable }`). The
    /// condition reads `exists` before any other property, which fails
    /// the test on an element that isn't there.
    @MainActor
    func keeps(
        for seconds: TimeInterval, since start: ContinuousClock.Instant = .now,
        _ condition: (XCUIElement) -> Bool
    ) -> Bool {
        let broke = eventually(until: start + .seconds(seconds)) { !condition(self) }
        if broke { report("\(self) stopped holding the condition within the \(seconds) s") }
        return !broke
    }

    /// Whether the element exists and `condition` holds of it, or both come
    /// to within `timeout` seconds: `{ $0.isEnabled }`. Existence is checked
    /// first: reading a property of an element that isn't there fails the
    /// test.
    @MainActor
    func satisfies(within timeout: TimeInterval, _ condition: (XCUIElement) -> Bool) -> Bool {
        eventually(within: timeout, for: "\(self) to hold the condition asked of it") {
            exists && condition(self)
        }
    }

    /// Whether the element holds the keyboard's focus, which XCTest reads
    /// on the Mac but names only in a predicate's key.
    @MainActor
    var hasKeyboardFocus: Bool {
        value(forKey: "hasKeyboardFocus") as? Bool == true
    }
}

/// Whichever of `one` and `other` exists first, waiting up to `timeout`
/// seconds for either; nil if neither comes. For a screen that may show
/// either.
@MainActor
func firstToAppear(
    _ one: XCUIElement, or other: XCUIElement, within timeout: TimeInterval
) -> XCUIElement? {
    let either = eventually(within: timeout, for: "\(one) or \(other) to appear") {
        one.exists || other.exists
    }
    guard either else { return nil }
    return one.exists ? one : other
}

extension XCUIElement {
    /// The switch or checkbox named `name` below the element, not the text
    /// beside it: SwiftUI draws a toggle as one or the other by where it
    /// sits (the lookups question's switches, Settings' checkboxes), so a
    /// test asks for either.
    @MainActor
    func toggle(named name: String) -> XCUIElement {
        let types = [ElementType.switch, .checkBox].map(\.rawValue)
        return descendants(matching: .any)
            .matching(NSPredicate(format: "elementType IN %@", types))[name]
    }
}
