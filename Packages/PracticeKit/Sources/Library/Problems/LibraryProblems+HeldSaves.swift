import Foundation

/// A save held for Try Again, tried before what would stand in for it.
extension LibraryProblems {
    /// Tries again, at once, each failed save of what `problem` saves,
    /// for the same owner, as ``tryAgain()`` would: one it would stand in
    /// for, and each change held over its subject unread, whichever
    /// window held it. So a change held while a person's setup of a song
    /// couldn't be read is saved before the setup is read again as the
    /// song opens, in that window or another, and the setup read holds
    /// it. One that fails again is said again, beginning "Still".
    public func saveHeld(before problem: Problem) {
        let held = failed.filter {
            $0.isFailedSave
                && (problem.standsIn(for: $0.problem) || $0.problem.isChangeHeld(over: problem))
        }
        var worked = false
        for item in held {
            guard case .atOnce(let work) = item.work else { continue }
            failed.removeAll { $0.id == item.id }
            if attempt(item.problem, work, retrying: item) { worked = true }
        }
        if worked { retriesThatWorked += 1 }
    }
}
