import PracticeVocabulary

extension PracticeStep {
    /// What the step works on, as the journal keeps it beside the step and
    /// ``PracticeItem/init(step:item:songPath:)`` reads it: a section's,
    /// a scale's or a chord change's identity; nil for a whole song, which
    /// is the session's, and for a step on no one item. `pathScale` is
    /// what a scale step that follows the path plays, and `review` what a
    /// review step plays.
    public func item(pathScale: ScaleStep?, review: ReviewTarget?) -> String? {
        switch self {
        case .hearIt(.part(_, let part)), .coldRun(.part(_, let part)), .song(.part(_, let part)),
            .eyesClosed(.part(_, let part)), .partMissedMost(.part(_, let part)):
            part.id
        case .drill(.scale(.chosen(let step))), .scaleFromMemory(.chosen(let step)): step.id
        case .drill(.scale(.nextOnPath)), .scaleFromMemory(.nextOnPath): pathScale?.id
        case .drill(.changes(.pair(let change))): change.id
        case .review: review?.item.key
        default: nil
        }
    }
}
