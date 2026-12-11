/// Whether the click is stopped, clicking, or counting something in: a
/// lead-in (``MetronomeSettings/leadingIn``) counts in what starts after
/// it, and the click carries on afterwards only if the person has it
/// running.
public enum ClickState: Equatable, Sendable {
    /// Silent.
    case stopped
    /// Clicking, as the person started it.
    case running
    /// Counting something in, then clicking on if `thenRunning`, or
    /// stopping.
    case leadingIn(thenRunning: Bool)

    /// Whether the person has the click running, a lead-in counting in
    /// before it included.
    public var isRunning: Bool { self == .running || self == .leadingIn(thenRunning: true) }

    /// Whether it counts something in now, the click carrying on after it
    /// or not.
    public var isLeadingIn: Bool {
        guard case .leadingIn = self else { return false }
        return true
    }

    /// The state after Start or Stop. A lead-in counts on whatever is
    /// pressed, so what it counts in still starts on its bar; only what
    /// follows it changes.
    public func toggled() -> ClickState {
        switch self {
        case .stopped: .running
        case .running: .stopped
        case .leadingIn(let thenRunning): .leadingIn(thenRunning: !thenRunning)
        }
    }

    /// The state as a lead-in starts, the click carrying on after it as
    /// it was.
    public func leadingIn() -> ClickState {
        .leadingIn(thenRunning: isRunning)
    }

    /// The state once a lead-in is over: running or stopped, as the person
    /// left it.
    public func leadInEnded() -> ClickState {
        guard case .leadingIn(let thenRunning) = self else { return self }
        return thenRunning ? .running : .stopped
    }

    /// What the click plays in this state, by `settings`.
    public func playing(_ settings: MetronomeSettings) -> MetronomeSettings {
        switch self {
        case .stopped, .running: settings
        case .leadingIn(let thenRunning): thenRunning ? settings.leadingIn : settings.leadInAlone
        }
    }
}
