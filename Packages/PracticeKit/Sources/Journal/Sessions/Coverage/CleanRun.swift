import Foundation

/// Clean warm reps in a row in one step, and the tempo they held.
public struct CleanRun: Equatable, Sendable {
    /// How many in a row.
    public let count: Int
    /// The tempo held, in BPM: the slowest rep's, or with enough to pass,
    /// the fastest of those many in a row, as Progress charts it. Nil when
    /// a rep had none.
    public let heldBPM: Int?
    /// The place among the session's steps of the step it was in, so a
    /// summary can say what it was of.
    public let stepIndex: Int

    /// `count` clean reps in a row, held at `heldBPM`, in the step at
    /// `stepIndex`.
    public init(count: Int, heldBPM: Int?, stepIndex: Int) {
        self.count = count
        self.heldBPM = heldBPM
        self.stepIndex = stepIndex
    }

    /// Whether it beats `other`: longer, or as long and held faster.
    fileprivate func beats(_ other: Self?) -> Bool {
        guard let other else { return true }
        return (count, heldBPM ?? 0) > (other.count, other.heldBPM ?? 0)
    }
}

extension Journal {
    /// `session`'s longest run of clean warm reps in a row, the faster on
    /// a tie, as Progress charts runs: back to back in one step over the
    /// same of the song, and over what passes the step, as the coach
    /// counts them, so a loop's or another section's are none. A number of runs is only
    /// half the story without the tempo they held: a run of `toPass` or
    /// more is held at its fastest `toPass` in a row. Nil without a clean
    /// warm rep.
    public func longestCleanRun(
        in session: PracticeSession, passingAt toPass: Int
    ) throws
        -> CleanRun?
    {
        var best: CleanRun?
        let steps = session.orderedSteps
        for stretch in try stretches(in: [session]) where stretch.isStepsOwn {
            guard let stepIndex = steps.firstIndex(where: { $0 === stretch.step }) else { continue }
            var run: [Int?] = []
            for rep in stretch.reps where !rep.isColdRun {
                run = rep.isClean ? run + [rep.tempoBPM] : []
                guard !run.isEmpty else { continue }
                let current = CleanRun(
                    count: run.count, heldBPM: Self.held(run, toPass: toPass), stepIndex: stepIndex)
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
