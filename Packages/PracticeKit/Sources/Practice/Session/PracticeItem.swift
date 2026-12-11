/// What a step or a goal works on (docs/design.md, *Today*): a goal with a
/// number names one, and only that item's reps count toward it.
public enum PracticeItem: Hashable, Sendable {
    /// A whole song, by its path in the library.
    case song(path: String)
    /// A section of a song, by its identity.
    case section(id: String)
    /// A scale in a position, by ``ScaleStep/id``.
    case scale(id: String)
    /// A chord change, by ``ChordChange/id``.
    case change(id: String)

    /// The item as the journal keeps it beside a goal: "song:Harbor Road".
    public var key: String {
        switch self {
        case .song(let path): "song:\(path)"
        case .section(let id): "section:\(id)"
        case .scale(let id): "scale:\(id)"
        case .change(let id): "change:\(id)"
        }
    }

    /// The item `key` names; nil for a key that names none.
    public init?(key: String) {
        guard let colon = key.firstIndex(of: ":") else { return nil }
        let value = String(key[key.index(after: colon)...])
        switch key[..<colon] {
        case "song": self = .song(path: value)
        case "section": self = .section(id: value)
        case "scale": self = .scale(id: value)
        case "change": self = .change(id: value)
        default: return nil
        }
    }

    /// What a saved step of `kind` worked on: the journal's `item` for the
    /// step, read by its kind, in a session on the song at `songPath`. Nil
    /// for a step on no one item.
    public init?(step kind: StepKind, item: String?, songPath: String?) {
        switch (kind, item) {
        case (.hearIt, let id?), (.song, let id?), (.eyesClosed, let id?), (.oneItem, let id?):
            self = .section(id: id)
        case (.hearIt, nil), (.song, nil), (.eyesClosed, nil), (.oneItem, nil):
            guard let songPath else { return nil }
            self = .song(path: songPath)
        case (.scale, let id?): self = .scale(id: id)
        // A review can be of any item, so it keeps the item's own key.
        case (.review, let key?):
            guard let item = PracticeItem(key: key) else { return nil }
            self = item
        case (.chordChanges, let id?): self = .change(id: id)
        default: return nil
        }
    }
}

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
