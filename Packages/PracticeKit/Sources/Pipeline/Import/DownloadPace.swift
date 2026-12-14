import Foundation

/// How long a download has left, from how fast it has come: a rate
/// smoothed over readings at least a second apart, each weighted by the
/// time it covers, so one fast moment moves it only part way while a
/// slowdown is followed; said only once the pace is steady, as a time
/// that jumps about is worse than none; and set aside while nothing comes.
public struct DownloadPace: Equatable, Sendable {
    /// What the download is said to have left.
    public enum Estimate: Equatable, Sendable {
        /// About this long.
        case left(Duration)
        /// Nothing has come for a few seconds: the connection dropped, or
        /// is slow to answer. A time said now would only grow.
        case waitingForConnection
    }

    /// How much had come, when.
    private struct Reading: Equatable, Sendable {
        let bytes: Int64
        let instant: ContinuousClock.Instant
    }

    /// Readings closer together than this are gathered into one.
    private static let gap = Duration.seconds(1)
    /// How long the download is watched before its pace is said.
    private static let steadyAfter = Duration.seconds(5)
    /// How long a pace is remembered: a reading covering this long moves
    /// the smoothed rate about two thirds of the way to its own, one
    /// covering a second about a fifth.
    private static let memory = Duration.seconds(5)
    /// How long nothing comes before the download is said to wait.
    private static let stallAfter = Duration.seconds(5)

    /// When the download was first seen.
    private var begun: ContinuousClock.Instant?
    /// The reading the rate was last taken from.
    private var measured: Reading?
    /// The latest reading.
    private var latest: Reading?
    /// When bytes last came.
    private var lastCame: ContinuousClock.Instant?
    /// Bytes a second, smoothed.
    private var rate: Double?

    /// A download not yet begun.
    public init() {}

    /// `bytes` of the download had come by `instant`.
    public mutating func note(_ bytes: Int64, at instant: ContinuousClock.Instant) {
        let reading = Reading(bytes: bytes, instant: instant)
        if lastCame == nil || bytes > latest?.bytes ?? 0 { lastCame = instant }
        latest = reading
        guard let measured else {
            begun = instant
            self.measured = reading
            return
        }
        let elapsed = instant - measured.instant
        guard elapsed >= Self.gap else { return }
        let now = Double(bytes - measured.bytes) / (elapsed / .seconds(1))
        let weight = 1 - exp(-(elapsed / Self.memory))
        rate = rate.map { $0 + weight * (now - $0) } ?? now
        self.measured = reading
    }

    /// What the download, `total` bytes in all, is said to have left at
    /// `now`: waiting, once nothing has come for a few seconds; else
    /// about how long, once its pace is steady; nil before.
    public func estimate(of total: Int64, at now: ContinuousClock.Instant) -> Estimate? {
        guard let begun, let measured, let latest, let lastCame else { return nil }
        if now - lastCame >= Self.stallAfter { return .waitingForConnection }
        guard let rate, rate > 0, measured.instant - begun >= Self.steadyAfter else { return nil }
        return .left(.seconds(Double(max(0, total - latest.bytes)) / rate))
    }
}
