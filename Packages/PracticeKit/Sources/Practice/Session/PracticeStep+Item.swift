import PracticeVocabulary

extension PracticeStep {
    /// What the step works on: its song or the song's part, a scale or a
    /// chord change. `pathScale` is what a scale step that follows the
    /// path plays, and `review` what a review step plays. Nil for a step
    /// on no one item.
    public func item(pathScale: ScaleStep?, review: ReviewTarget?) -> PracticeItem? {
        switch self {
        case .drill(.scale(.chosen(let step))), .scaleFromMemory(.chosen(let step)):
            .scale(id: step.id)
        case .drill(.scale(.nextOnPath)), .scaleFromMemory(.nextOnPath):
            pathScale.map { .scale(id: $0.id) }
        case .drill(.changes(.pair(let change))): .change(id: change.id)
        case .review: review?.item
        default: song?.item
        }
    }
}

extension SongFocus {
    /// What it works on: the whole song, or the part.
    public var item: PracticeItem {
        switch self {
        case .whole(let path): .song(path: path)
        case .part(_, let part): .section(id: part.id)
        }
    }
}
