/// What a step or a goal works on (docs/design.md, *Today*): a goal with a
/// number names one, and only that item's reps count toward it.
public enum PracticeItem: Hashable, Sendable {
    /// A whole song, by its ID.
    case song(SongID)
    /// A section of a song, by its identity.
    case section(id: SectionID)
    /// A scale in a position, by its identity in the scale path.
    case scale(id: String)
    /// A chord change, by its identity.
    case change(id: String)

    /// The item as the journal keeps it beside a goal: "song:" and the
    /// song's ID, or the kind and identity of a section, scale or change.
    public var key: String {
        switch self {
        case .song(let id): "song:\(id.folderName)"
        case .section(let id): "section:\(id.text)"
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
        case "section":
            guard let id = SectionID(text: value) else { return nil }
            self = .section(id: id)
        case "scale": self = .scale(id: value)
        case "change": self = .change(id: value)
        default: return nil
        }
    }
}
