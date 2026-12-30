import Journal

/// A rest that ends only when the test says (``end()``), so a test of what
/// waits for a control to rest never waits for time to pass.
@MainActor
final class HeldRest: RestTimer {
    private var rested: (@MainActor () -> Void)?

    func restart(then rested: @escaping @MainActor () -> Void) {
        self.rested = rested
    }

    func cancel() {
        rested = nil
    }

    /// Ends the wait going, running what waited; nothing when none is.
    func end() {
        let rested = rested
        self.rested = nil
        rested?()
    }
}
