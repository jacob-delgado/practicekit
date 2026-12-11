/// The tuner screens open at once (the Tuner window, the tuner the app
/// opens on, a session's Tune step), which hear the guitar through one
/// input: closing one stops the input only when it was the last, so a
/// screen still open never shows a tuner that hears nothing.
public struct TunerScreens: Equatable, Sendable {
    private var openCount = 0

    /// None open.
    public init() {}

    /// A screen opened.
    public mutating func opened() {
        openCount += 1
    }

    /// A screen closed; returns whether it was the last open, so the input
    /// stops.
    public mutating func closed() -> Bool {
        openCount = max(0, openCount - 1)
        return openCount == 0
    }
}
