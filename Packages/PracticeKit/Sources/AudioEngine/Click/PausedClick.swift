import Foundation

/// The paused song's own click as the main actor keeps it: played on or
/// not, and where the beat lights count it from. The render thread plays
/// it on (``ClickPlayedOn``) from what the player's control says
/// (``playsOn``, as ``PracticePlayer/clickPlaysOn``), so here it is
/// counted from where and when it started, at the speed the song plays.
/// One value, so the control and the count never disagree.
public enum PausedClick: Equatable, Sendable {
    /// Not played on: off, on for Play, or the song plays.
    case notPlayedOn
    /// Played on from where the song stands, counted from `count`.
    case playsOn(Count)
    /// Play was pressed over it: it plays on, still counted from `count`,
    /// until the song is heard moving from where it stood, and the song's
    /// own click carries on from it.
    case handingOver(Count)

    /// Where and when a click played on started.
    public struct Count: Equatable, Sendable {
        /// The song frame it counts from.
        let frame: Double
        /// When, in seconds of a clock the caller keeps.
        let since: TimeInterval
        /// Where the song stands: after Play, until it is heard moving
        /// from there, it waits for its click, and the click played on
        /// goes on.
        let songAt: Int

        /// The song frame it is at, `now`, at `speed`, `rate` frames a
        /// second.
        func frame(at now: TimeInterval, speed: Double, rate: Double) -> Double {
            frame + (now - since) * rate * speed
        }
    }

    /// Whether the song's callback plays it on: what the player's control
    /// says. Not while it hands over, which Play's own change of the
    /// control starts.
    public var playsOn: Bool {
        if case .playsOn = self { true } else { false }
    }

    /// The song frame the click heard is at, `now`, the song at
    /// `position` and playing or not, at `speed` and `rate` frames a
    /// second, for the beat lights: the click's played on while paused,
    /// and after Play, until the song is heard moving; else the song's as
    /// it plays. Nil while paused with none played on.
    public func frameHeard(
        songAt position: Int, isPlaying: Bool, at now: TimeInterval, speed: Double, rate: Double
    ) -> Int? {
        if let count, !isPlaying || position == count.songAt {
            return Int(count.frame(at: now, speed: speed, rate: rate))
        }
        return isPlaying ? position : nil
    }

    /// The count of a click played on, or handing over; nil with none.
    private var count: Count? {
        switch self {
        case .notPlayedOn: nil
        case .playsOn(let count), .handingOver(let count): count
        }
    }
}

/// How the paused click changes, as the person and the song change it.
extension PausedClick {
    /// Plays it on, `now`, from song frame `frame`, where the song is
    /// paused; one played on or handing over already goes on as it is.
    public mutating func playOn(from frame: Int, at now: TimeInterval) {
        guard self == .notPlayedOn else { return }
        self = .playsOn(Count(frame: Double(frame), since: now, songAt: frame))
    }

    /// Stops playing it on while the song is paused. One handing over,
    /// the song playing, goes on until the song comes in.
    public mutating func stop() {
        if playsOn { self = .notPlayedOn }
    }

    /// Play, in the same change of the player's control as the song
    /// starts: one played on hands over to the song's own.
    public mutating func handOver() {
        if case .playsOn(let count) = self { self = .handingOver(count) }
    }

    /// The song paused: one handing over is done. One still played on,
    /// as Record that couldn't start leaves it, goes on.
    public mutating func songPaused() {
        if case .handingOver = self { self = .notPlayedOn }
    }

    /// The song moved while paused, to song frame `frame`, `now`: the
    /// renderer plays it on again from there, and it counts from there.
    public mutating func songMoved(to frame: Int, at now: TimeInterval) {
        countAgain(from: frame, at: now)
    }

    /// The hold on it lifted, `now`, the song at song frame `frame`: held
    /// silent, the renderer stopped it, and plays it on again from where
    /// the song stands, so it counts again from there.
    public mutating func letGo(songAt frame: Int, at now: TimeInterval) {
        countAgain(from: frame, at: now)
    }

    /// The speed changed, `now`, from `old`: it counts on at the new one
    /// from where it is, `rate` frames a second.
    public mutating func followSpeed(from old: Double, at now: TimeInterval, rate: Double) {
        guard let count else { return }
        let counted = Count(
            frame: count.frame(at: now, speed: old, rate: rate), since: now, songAt: count.songAt)
        self = playsOn ? .playsOn(counted) : .handingOver(counted)
    }

    /// One played on counts again from song frame `frame`, `now`.
    private mutating func countAgain(from frame: Int, at now: TimeInterval) {
        guard playsOn else { return }
        self = .playsOn(Count(frame: Double(frame), since: now, songAt: frame))
    }
}
