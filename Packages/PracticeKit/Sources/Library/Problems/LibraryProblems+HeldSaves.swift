import Foundation

/// A save held for Try Again, tried before what would stand in for it.
extension LibraryProblems {
    /// Tries again, at once, each failed save that `problem`, a save of
    /// the same subject for the same owner, would stand in for, as
    /// ``tryAgain()`` would: a change held while a person's setup of a
    /// song couldn't be read is saved before the setup is read again as
    /// the song opens, so the setup read holds it, and the next save of
    /// the setup, which stands in for it, drops nothing. One that fails
    /// again is said again, beginning "Still".
    public func saveHeld(before problem: Problem) {
        let held = failed.filter { $0.isFailedSave && problem.standsIn(for: $0.problem) }
        var worked = false
        for item in held {
            guard case .atOnce(let work) = item.work else { continue }
            failed.removeAll { $0.id == item.id }
            if attempt(item.problem, work, retrying: item) { worked = true }
        }
        if worked { retriesThatWorked += 1 }
    }
}
