/// The tuner screens open at once (the Tuner window, the tuner the app
/// opens on, a session's Tune step), which hear the guitar through one
/// input. The first to open starts it, once, however many open while the
/// microphone is asked for; it stops only as the last closes, so a screen
/// still open never shows a tuner that hears nothing, and a start answered
/// after every screen closed leaves the microphone off.
public struct TunerScreens: Equatable, Sendable {
    /// Where the shared input is.
    private enum Input: Equatable, Sendable {
        /// Not heard: none started it, the last screen closed, or its start
        /// failed.
        case off
        /// Started by a screen, waiting on the microphone's permission.
        case starting
        /// Heard.
        case heard
    }

    private var openCount = 0
    private var input = Input.off

    /// None open.
    public init() {}

    /// Whether a start is still to go on: a screen is open, and no other
    /// start has heard the input since this one began.
    public var isStarting: Bool { input == .starting }

    /// A screen opens; returns whether it starts the input: none heard it
    /// or was starting it, as at first or after a start failed.
    public mutating func open() -> Bool {
        openCount += 1
        guard input == .off else { return false }
        input = .starting
        return true
    }

    /// The start ``open()`` began ended, the input heard or not.
    public mutating func finishStart(hearing: Bool) {
        guard input == .starting else { return }
        input = hearing ? .heard : .off
    }

    /// A screen closes; returns whether the input stops: the last closed
    /// while it was heard. The last closing while it starts leaves it off
    /// with nothing to stop.
    public mutating func close() -> Bool {
        openCount = max(0, openCount - 1)
        guard openCount == 0 else { return false }
        defer { input = .off }
        return input == .heard
    }
}
