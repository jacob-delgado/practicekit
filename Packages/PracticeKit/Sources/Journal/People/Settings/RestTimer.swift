/// The wait for a control that moves, a slider or a knob, to come to rest,
/// so its change is kept once, as its last move left it: each move starts
/// the wait afresh, and what waits runs only once a wait ends uncalled off.
/// The app's waits a time on the clock (``TimedRest``); a test's ends when
/// the test says, so it never waits for time to pass. A seam only tests
/// pass, so the package's: the app takes the clock's.
@MainActor
package protocol RestTimer: AnyObject {
    /// Calls off the wait going, if any, and starts another, which runs
    /// `rested` once it ends.
    func restart(then rested: @escaping @MainActor () -> Void)
    /// Calls off the wait going, if any: what it would have run never
    /// runs.
    func cancel()
}

/// A control at rest once it hasn't moved for a time, on the clock.
@MainActor
package final class TimedRest: RestTimer {
    private let restingTime: Duration
    private var wait: Task<Void, Never>?

    /// Rests `restingTime` after the last move.
    package init(_ restingTime: Duration) {
        self.restingTime = restingTime
    }

    /// Calls off the wait going, if any, and runs `rested` once
    /// `restingTime` passes with no other move.
    package func restart(then rested: @escaping @MainActor () -> Void) {
        wait?.cancel()
        wait = Task { [restingTime] in
            do {
                try await Task.sleep(for: restingTime)
            } catch {
                return  // Called off: a later move waits again, or all was kept.
            }
            // Called off as the sleep ended, its wake already queued.
            guard !Task.isCancelled else { return }
            rested()
        }
    }

    /// Calls off the wait going, if any.
    package func cancel() {
        wait?.cancel()
        wait = nil
    }
}
