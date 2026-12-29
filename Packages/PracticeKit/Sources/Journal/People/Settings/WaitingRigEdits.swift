import PracticeVocabulary

/// A person's rig changes, waiting to be kept: each rig's once its knob
/// rests, so turning one writes once, and all of them at once as someone
/// else is about to practice, the window goes or the app quits
/// (``saveNow()``). Each is kept as theirs who made it, writing only the
/// settings changed in it, so a change another window kept meanwhile to
/// the same rig stays.
@MainActor
public final class WaitingRigEdits {
    /// Runs `write`, which keeps `person`'s rig in `slot`; one that fails
    /// is said, as theirs, with Try Again running it again.
    public typealias Attempt =
        @MainActor (
            _ slot: RigSlot, _ person: Person, _ write: @escaping @MainActor () throws -> Void
        ) -> Void

    private let journal: Journal
    private let restingTime: Duration
    private let attempt: Attempt
    /// The changes waiting, by rig, and whose they are.
    private var waiting: (person: Person, edits: [RigSlot: RigEdit])?
    private var restTimer: Task<Void, Never>?

    /// Changes kept in `journal` through `attempt`, `restingTime` after
    /// the last.
    public init(
        journal: Journal, restingTime: Duration = .milliseconds(500),
        attempt: @escaping Attempt
    ) {
        self.journal = journal
        self.restingTime = restingTime
        self.attempt = attempt
    }

    /// Records `changed`, `person`'s rig in `slot` changed from `kept`,
    /// to keep once no change follows for the resting time. Changes of
    /// someone else's still waiting are kept first, as theirs.
    public func record(
        _ changed: Rig, changedFrom kept: Rig, in slot: RigSlot, of person: Person
    ) {
        if let waiting, waiting.person.id != person.id { saveNow() }
        var edits = waiting?.edits ?? [:]
        edits[slot, default: RigEdit(of: kept)].record(changed)
        waiting = (person, edits)
        restAgain()
    }

    /// Keeps every change still waiting now, as theirs who made it, a rig
    /// at a time from A.
    public func saveNow() {
        restTimer?.cancel()
        restTimer = nil
        guard let (person, edits) = waiting else { return }
        waiting = nil
        let journal = journal
        for (slot, edit) in edits.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            attempt(slot, person) { try journal.updateRig(in: slot, of: person, with: edit) }
        }
    }

    private func restAgain() {
        restTimer?.cancel()
        restTimer = Task { [weak self, restingTime] in
            do {
                try await Task.sleep(for: restingTime)
            } catch {
                return  // Cancelled: a later change rests again, or all were kept.
            }
            self?.saveNow()
        }
    }
}
