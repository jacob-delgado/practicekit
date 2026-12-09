import Foundation

/// What a correction of a song's tempo moved, as it was before
/// (``Journal/rescaleTempos(ofSong:items:by:recordedBefore:)``), for
/// ``Journal/restoreTempos(_:recordedBefore:)`` to put back exactly.
/// Moving a tempo back doesn't: each moved tempo is rounded to a whole
/// BPM, so 91 halves to 46 and 46 doubles to 92. What was kept at the new
/// tempo since moves back by the change undone.
public struct MovedTempos: Sendable {
    /// A tempo goal's words and number before they moved.
    struct GoalTempo: Sendable {
        /// What it said ("at 91 BPM").
        let text: String
        /// Its target.
        let target: Int
    }

    /// The song moved, and the keys goals and reviews name it and its
    /// parts by.
    let songPath: String
    let items: Set<String>
    /// How its full speed changed.
    let change: FullSpeedChange
    /// Each moved run's tempo before, by ``RepRecord/id``.
    let runTempos: [UUID: Int]
    /// Each moved tempo goal before, by ``Goal/id``.
    let goalTempos: [UUID: GoalTempo]

    /// The tempos of `runs` and `goals` of the song at `songPath` as they
    /// are, before they move by `change`. A run with no tempo has none to
    /// move.
    init(
        songPath: String, items: Set<String>, change: FullSpeedChange, runs: [RepRecord],
        goals: [(Goal, GoalTarget)]
    ) {
        self.songPath = songPath
        self.items = items
        self.change = change
        runTempos = Dictionary(
            runs.compactMap { run in run.tempoBPM.map { (run.id, $0) } },
            uniquingKeysWith: { first, _ in first })
        goalTempos = Dictionary(
            goals.map { goal, target in
                (goal.id, GoalTempo(text: goal.text, target: target.value))
            },
            uniquingKeysWith: { first, _ in first })
    }
}
