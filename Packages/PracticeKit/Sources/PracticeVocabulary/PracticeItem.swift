/// What a step or a goal works on (docs/design.md, *Today*): a goal with a
/// number names one, and only that item's reps count toward it.
public enum PracticeItem: Hashable, Sendable {
    /// A whole song, by its ID.
    case song(SongID)
    /// A section of a song, by its identity.
    case section(id: String)
    /// A scale in a position, by its identity in the scale path.
    case scale(id: String)
    /// A chord change, by its identity.
    case change(id: String)

    /// The item as the journal keeps it beside a goal: "song:" and the
    /// song's ID, or the kind and identity of a section, scale or change.
    public var key: String {
        switch self {
        case .song(let id): "song:\(id.folderName)"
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
        case "song":
            guard let id = SongID(folderName: value) else { return nil }
            self = .song(id)
        case "section": self = .section(id: value)
        case "scale": self = .scale(id: value)
        case "change": self = .change(id: value)
        default: return nil
        }
    }

    /// The item as the journal keeps it beside a step of `kind`, which
    /// ``init(step:item:song:)`` reads back: a section's, a scale's or
    /// a chord change's identity, or for a review any item's key. Nil for
    /// a whole song on a step that plays one, which is the session's song,
    /// and for an item a step of `kind` can't work on.
    public func stepItem(for kind: StepKind) -> String? {
        switch (kind, self) {
        case (.review, _): key
        case (.hearIt, .section(let id)), (.song, .section(let id)),
            (.eyesClosed, .section(let id)), (.oneItem, .section(let id)),
            (.scale, .scale(let id)), (.chordChanges, .change(let id)):
            id
        default: nil
        }
    }

    /// What a saved step of `kind` worked on: the journal's `item` for the
    /// step, read by its kind, in a session on `song`. Nil for a step on no
    /// one item.
    public init?(step kind: StepKind, item: String?, song: SongID?) {
        switch (kind, item) {
        case (.hearIt, let id?), (.song, let id?), (.eyesClosed, let id?), (.oneItem, let id?):
            self = .section(id: id)
        case (.hearIt, nil), (.song, nil), (.eyesClosed, nil), (.oneItem, nil):
            guard let song else { return nil }
            self = .song(song)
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
