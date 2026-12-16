/// Why the coach offered help. The journal keeps it by its raw value.
public enum HelpReason: String, Sendable, CaseIterable {
    /// Misses in a row reached the method's number.
    case missesInARow
    /// The person said they're stuck.
    case stuck
    /// The person said they feel tense.
    case tense

    /// The help card's title: "Three misses in a row".
    public var title: String {
        switch self {
        case .missesInARow: "Three misses in a row"
        case .stuck: "Stuck"
        case .tense: "Feeling tense"
        }
    }
}
