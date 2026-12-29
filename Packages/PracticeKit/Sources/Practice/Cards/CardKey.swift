/// A key that presses one of the flash card's buttons, as the Cards menu
/// gives it: shown beside its button as the keyboard marks it, and named
/// in the button's help tag, so a person learns it without the menu.
public enum CardKey: Sendable {
    /// Return: Show Answer, I Knew It, and the way on from an empty deck.
    case returnKey
    /// Delete: Not Yet.
    case delete
    /// P: Play the Sound.
    case letterP

    /// The key as the keyboard marks it: "↩", "⌫", "P".
    public var symbol: String {
        switch self {
        case .returnKey: "↩"
        case .delete: "⌫"
        case .letterP: "P"
        }
    }

    /// The key's name: "Return", "Delete", "P".
    public var name: String {
        switch self {
        case .returnKey: "Return"
        case .delete: "Delete"
        case .letterP: "P"
        }
    }

    /// The help tag of the button the key presses: "I Knew It (Return)".
    public func help(naming title: String) -> String { "\(title) (\(name))" }
}
