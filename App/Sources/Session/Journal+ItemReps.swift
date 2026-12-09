import Journal
import Practice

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
