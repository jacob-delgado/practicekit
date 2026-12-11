import Foundation

/// The tuner the app opens on: the last string it heard, and when the
/// guitar was in tune there. The person says so with "I'm in Tune", or
/// leaves for another screen once the string they tuned last is in tune.
public struct LaunchTuning: Equatable, Sendable {
    /// When the guitar was in tune at the tuner, if it was.
    public private(set) var tunedAt: Date?
    /// The last string heard, kept through the silence after it rings out.
    private var lastHeard: TunerReading?

    /// Not tuned, nothing heard.
    public init() {}

    /// Notes what was heard: `nil`, silence, keeps the last reading.
    public mutating func hear(_ reading: TunerReading?) {
        if let reading { lastHeard = reading }
    }

    /// The person said the guitar is in tune, at `date`.
    public mutating func sayTuned(at date: Date) {
        tunedAt = date
    }

    /// The person left the tuner for another screen at `date`: the guitar
    /// counts as in tune then if the last string heard was.
    public mutating func leave(at date: Date) {
        if lastHeard?.isInTune == true { tunedAt = date }
    }
}
