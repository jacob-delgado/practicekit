/// Back and Forward through the screens visited in a window, as a browser
/// does: visiting a new screen after going back drops the screens ahead.
public struct History<Place: Hashable & Sendable>: Equatable, Sendable {
    /// The screen showing now.
    public private(set) var current: Place?
    private var behind: [Place] = []
    private var ahead: [Place] = []

    /// A history starting at `start`.
    public init(start: Place? = nil) {
        current = start
    }

    /// Whether Back has somewhere to go.
    public var canGoBack: Bool { !behind.isEmpty }
    /// Whether Forward has somewhere to go.
    public var canGoForward: Bool { !ahead.isEmpty }

    /// Shows `place`, remembering where it came from. Showing the current
    /// place again changes nothing.
    public mutating func visit(_ place: Place?) {
        guard place != current else { return }
        if let current { behind.append(current) }
        current = place
        ahead.removeAll()
    }

    /// Goes back one screen.
    public mutating func goBack() {
        guard let previous = behind.popLast() else { return }
        if let current { ahead.append(current) }
        current = previous
    }

    /// Goes forward one screen.
    public mutating func goForward() {
        guard let next = ahead.popLast() else { return }
        if let current { behind.append(current) }
        current = next
    }
}
