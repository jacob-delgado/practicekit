import Foundation

/// Clean warm reps in a row in one step, and the tempo they held.
public struct CleanRun: Equatable, Sendable {
    /// How many in a row.
    public let count: Int
    /// The tempo held, in BPM: the slowest rep's, or with enough to pass,
    /// the fastest of those many in a row, as Progress charts it. Nil when
    /// a rep had none.
    public let heldBPM: Int?

    /// `count` clean reps in a row, held at `heldBPM`.
    public init(count: Int, heldBPM: Int?) {
        self.count = count
        self.heldBPM = heldBPM
    }

    /// Whether it beats `other`: longer, or as long and held faster.
    fileprivate func beats(_ other: Self?) -> Bool {
        guard let other else { return true }
        return (count, heldBPM ?? 0) > (other.count, other.heldBPM ?? 0)
    }
}

extension PracticeSession {
    /// Its longest run of clean warm reps in a row in one step, the faster
    /// on a tie: a number of runs is only half the story without the
    /// tempo they held. A run of `toPass` or more is held at its fastest
    /// `toPass` in a row, as Progress charts it. Nil without a clean warm
    /// rep.
    public func longestCleanRun(passingAt toPass: Int) -> CleanRun? {
        var best: CleanRun?
        for step in orderedSteps {
            var run: [Int?] = []
            for rep in step.orderedReps where !rep.isColdRun {
                run = rep.isClean ? run + [rep.tempoBPM] : []
                guard !run.isEmpty else { continue }
                let current = CleanRun(count: run.count, heldBPM: Self.held(run, toPass: toPass))
                if current.beats(best) { best = current }
            }
        }
        return best
    }

    /// The tempo `tempos` held, a run in a row: the slowest, or with
    /// `toPass` or more, the fastest window of `toPass` with a tempo each.
    private static func held(_ tempos: [Int?], toPass: Int) -> Int? {
        let window = max(1, toPass)
        guard tempos.count >= window else {
            return tempos.contains(nil) ? nil : tempos.compactMap { $0 }.min()
        }
        return (0...(tempos.count - window)).compactMap { start in
            let held = tempos[start..<start + window]
            return held.contains(nil) ? nil : held.compactMap { $0 }.min()
        }.max()
    }
}
