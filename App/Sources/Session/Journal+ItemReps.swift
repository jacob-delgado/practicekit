import Coaching
import Journal
import Practice
import PracticeVocabulary

extension Journal {
    /// The reps of `session`, in order, in stretches played back to back,
    /// with what they worked on: a song, a part, a scale or a chord change;
    /// nil for a step on no one item. In a step on the song, a stretch over
    /// one of its sections is that section's, and one over a plain loop or
    /// to the click alone is left out, being neither the song's nor a
    /// section's.
    func itemReps(of session: PracticeSession) throws -> [(item: PracticeItem?, reps: [RepRecord])]
    {
        let details = try details(of: session)
        return try stretches(in: [session]).compactMap { group in
            switch group.coverage {
            case .section(let id, _):
                return (.section(id: id), group.reps)
            case .loop, .clickAlone:
                return nil
            case .wholeSong, nil:
                let item = StepKind(rawValue: group.step.kind).flatMap {
                    PracticeItem(
                        step: $0, item: details[group.step.order]?.item,
                        songPath: session.songPath)
                }
                return (item, group.reps)
            }
        }
    }
}

extension Journal {
    /// The runs through whole songs `runs` holds that reviewed them, as
    /// Practice reads them, oldest first: a play-through of a song not
    /// learned yet, or a run over one part, says nothing of keeping it.
    static func songReviews(among runs: [ReviewRun]) -> [ReviewTarget.Run] {
        runs.compactMap { run in
            guard run.isWholeReview, case .song(let path) = PracticeItem(key: run.item) else {
                return nil
            }
            return ReviewTarget.Run(
                path: path, playedAt: run.playedAt, stopped: run.ending == .stopped)
        }
    }
}
