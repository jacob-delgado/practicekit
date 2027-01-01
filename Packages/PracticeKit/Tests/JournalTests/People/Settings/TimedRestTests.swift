import Journal
import Testing

/// The app's rest on the clock: what waits runs once the last move rests,
/// and never for a move a later one or a cancel called off. Every other
/// test holds the rest (`HeldRest`), so only these wait for time to pass,
/// a few milliseconds; the limit stands only for a rest that never ends,
/// and allows for the whole target's run, each rest's end queued for the
/// main actor behind it. CI took 529 and 594 seconds on 2027-01-01, and
/// once more than 600, so the limit is about twice that.
@MainActor
@Suite(.timeLimit(.minutes(20)))
struct TimedRestTests {
    /// What ran, in order, and a wait for the next to run.
    @MainActor
    private final class Ran {
        private(set) var names: [String] = []
        private var waiting: CheckedContinuation<Void, Never>?

        /// What `name` runs: noted, ending a wait for it.
        func run(_ name: String) -> @MainActor () -> Void {
            {
                self.names.append(name)
                self.waiting?.resume()
                self.waiting = nil
            }
        }

        /// Waits for the next to run.
        func next() async {
            await withCheckedContinuation { waiting = $0 }
        }
    }

    /// A move during the wait starts it afresh: only the last move's runs.
    @Test func aMoveDuringTheWaitRunsOnlyTheLastOnce() async {
        // Arrange
        let rest = TimedRest(.milliseconds(20))
        let ran = Ran()

        // Act
        rest.restart(then: ran.run("first"))
        rest.restart(then: ran.run("last"))
        await ran.next()

        // Assert
        #expect(ran.names == ["last"])
    }

    /// A wait called off never runs, though another starts after it,
    /// whose run would come after the first's.
    @Test func aWaitCalledOffNeverRuns() async {
        // Arrange
        let rest = TimedRest(.milliseconds(20))
        let ran = Ran()
        rest.restart(then: ran.run("called off"))

        // Act
        rest.cancel()
        rest.restart(then: ran.run("after"))
        await ran.next()

        // Assert
        #expect(ran.names == ["after"])
    }
}
