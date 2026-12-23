/// Whether the click is stopped, clicking, or counting something in: a
/// lead-in (``MetronomeSettings/leadingIn``) counts in what starts after
/// it, by the settings it began with, and the click carries on afterwards
/// only if the person has it running.
public enum ClickState: Equatable, Sendable {
    /// Silent.
    case stopped
    /// Clicking, as the person started it.
    case running
    /// Counting something in by `settings`, those as it began, so it
    /// lasts as long as what it counts in was promised whatever changes
    /// meanwhile; then clicking on if `thenRunning`, or stopping.
    case leadingIn(by: MetronomeSettings, thenRunning: Bool)

    /// Whether the person has the click running, a lead-in counting in
    /// before it included.
    public var isRunning: Bool {
        switch self {
        case .stopped: false
        case .running: true
        case .leadingIn(_, let thenRunning): thenRunning
        }
    }

    /// Whether it counts something in now, the click carrying on after it
    /// or not.
    public var isLeadingIn: Bool { leadInSettings != nil }

    /// The settings a lead-in under way counts by; nil with none.
    public var leadInSettings: MetronomeSettings? {
        guard case .leadingIn(let settings, _) = self else { return nil }
        return settings
    }

    /// The state after Start or Stop. A lead-in counts on whatever is
    /// pressed, so what it counts in still starts on its bar; only what
    /// follows it changes.
    public func toggled() -> ClickState {
        switch self {
        case .stopped: .running
        case .running: .stopped
        case .leadingIn(let settings, let thenRunning):
            .leadingIn(by: settings, thenRunning: !thenRunning)
        }
    }

    /// The state as a lead-in starts by `settings`, the click carrying on
    /// after it as it was.
    public func leadingIn(by settings: MetronomeSettings) -> ClickState {
        .leadingIn(by: settings, thenRunning: isRunning)
    }

    /// The state once a lead-in is over: running or stopped, as the person
    /// left it.
    public func leadInEnded() -> ClickState {
        guard case .leadingIn(_, let thenRunning) = self else { return self }
        return thenRunning ? .running : .stopped
    }

    /// What the click plays in this state: `settings`, or a lead-in's
    /// count-in by its own, then its rhythm or nothing.
    public func playing(_ settings: MetronomeSettings) -> MetronomeSettings {
        switch self {
        case .stopped, .running: settings
        case .leadingIn(let leadIn, let thenRunning):
            thenRunning ? leadIn.leadingIn : leadIn.leadInAlone
        }
    }
}
