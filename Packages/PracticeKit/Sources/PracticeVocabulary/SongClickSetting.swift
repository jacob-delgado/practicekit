/// The song's own click as the person set it: on or off, and how loud it
/// plays while on, kept while it is off, so turning it back on finds it
/// as it was. The player hands the renderer its ``volume``.
public struct SongClickSetting: Equatable, Sendable {
    /// How loud the click can be set, quiet to full.
    public static let levels: ClosedRange<Float> = 0.05...1
    /// How loud a click never set plays.
    public static let startingLevel: Float = 0.8

    /// Whether it clicks.
    public private(set) var isOn: Bool
    /// How loud it plays while on, kept within ``levels``: a level of 0
    /// would read as on and play nothing.
    public var level: Float {
        didSet { level = Self.kept(level) }
    }

    /// Off, at the starting level.
    public init() {
        isOn = false
        level = Self.startingLevel
    }

    /// The click as `volume` plays it: off at 0, else on at that level,
    /// or the nearest of ``levels``.
    public init(volume: Float) {
        isOn = volume > 0
        level = volume > 0 ? Self.kept(volume) : Self.startingLevel
    }

    /// `level` within ``levels``; the starting level for what is no
    /// number.
    private static func kept(_ level: Float) -> Float {
        guard level.isFinite else { return startingLevel }
        return min(max(level, levels.lowerBound), levels.upperBound)
    }

    /// What it plays at: its level while on, 0 while off.
    public var volume: Float { isOn ? level : 0 }

    /// Turns it on, at its level.
    public mutating func turnOn() {
        isOn = true
    }

    /// Turns it off.
    public mutating func turnOff() {
        isOn = false
    }
}
