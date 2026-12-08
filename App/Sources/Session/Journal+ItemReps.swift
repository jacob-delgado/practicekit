import Journal
import Practice

extension Journal {
    /// The reps of each step of `session`, in order, with what they worked
    /// on: a song, a part, a scale or a chord change; nil for a step on no
    /// one item. A step on the song keeps apart the reps over one of its
    /// sections, which are that section's, and leaves out those over a
    /// plain loop, which are neither the song's nor a section's.
    func itemReps(of session: PracticeSession) throws -> [(item: PracticeItem?, reps: [RepRecord])]
    {
        let details = try details(of: session)
        return try repsByCoverage(in: session).compactMap { group in
            switch group.coverage {
            case .section(let id, _):
                return (.section(id: id), group.reps)
            case .loop:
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
