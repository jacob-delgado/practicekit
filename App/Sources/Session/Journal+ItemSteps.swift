import Journal
import Practice

extension Journal {
    /// Each step of `session` in order, with what it worked on: a song, a
    /// part, a scale or a chord change; nil for a step on no one item.
    func itemSteps(of session: PracticeSession) throws -> [(item: PracticeItem?, step: SessionStep)]
    {
        let details = try details(of: session)
        return session.orderedSteps.map { step in
            let item = StepKind(rawValue: step.kind).flatMap {
                PracticeItem(step: $0, item: details[step.order]?.item, songPath: session.songPath)
            }
            return (item, step)
        }
    }
}
