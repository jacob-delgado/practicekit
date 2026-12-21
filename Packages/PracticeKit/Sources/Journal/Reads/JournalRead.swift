/// A value the journal keeps for everyone, as a window holds it: unread
/// until it is read, then read. A window changes only a value it read,
/// so a change never puts the little it shows in place of all the
/// journal keeps: a read that failed leaves it unread, and a change to
/// it is refused.
public enum JournalRead<Value> {
    /// Not read yet, or its read failed.
    case unread
    /// Read, and changed since only by the window that holds it.
    case read(Value)

    /// A change refused, as the value it would change wasn't read.
    public struct NotRead: Error, Equatable {}

    /// The value read; nil while unread.
    public var value: Value? {
        if case .read(let value) = self { value } else { nil }
    }

    /// Whether it was read: a value read as none, as a song with no
    /// lyrics, is read.
    public var isRead: Bool {
        if case .read = self { true } else { false }
    }

    /// Changes the value read with `change`, and returns it changed, for
    /// the journal to keep. Throws ``NotRead`` while unread, changing
    /// nothing.
    @discardableResult
    public mutating func change(_ change: (inout Value) -> Void) throws(NotRead) -> Value {
        guard case .read(var value) = self else { throw NotRead() }
        change(&value)
        self = .read(value)
        return value
    }

    /// The value read moved by `transform`, as a window shows it; unread
    /// stays unread.
    public func map<Moved>(_ transform: (Value) -> Moved) -> JournalRead<Moved> {
        switch self {
        case .unread: .unread
        case .read(let value): .read(transform(value))
        }
    }
}

extension JournalRead: Equatable where Value: Equatable {}
extension JournalRead: Sendable where Value: Sendable {}
