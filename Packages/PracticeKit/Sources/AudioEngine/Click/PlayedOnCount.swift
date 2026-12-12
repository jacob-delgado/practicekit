import Foundation

/// The song's own click played on over the paused song, as the main
/// actor counts it, from the first click played on until the song next
/// pauses: where and when it started, for the beat lights, and whether
/// the song's callback plays it on (``isPlayedOn``, which the player's
/// ``PracticePlayer/isClickPlayedOn`` is set from). The render thread
/// plays it (``ClickPlayedOn``), counted here at the speed the song plays.
/// One value, so the control's flag and the lights' count never
/// disagree. Every event has an answer in every state, so none throws:
/// one that doesn't concern it leaves it as it is.
public enum PlayedOnCount: Equatable, Sendable {
    /// Not played on: off, on for Play, or the song plays.
    case notPlayedOn
    /// Played on over the paused song, counted from `start`.
    case playingOn(Start)
    /// Play was pressed over it, where the song stood or with a jump: it
    /// plays on, still counted from `start`, through the song's wait and
    /// over its opening, until the player reports the song's own click
    /// heard taking over from it (``clickHandedOver()``).
    case handingOver(Start)
    /// Play stopped it: held silent and never heard, or counted in, which
    /// the song's callback stops it for. Kept, uncounted, only so a run
    /// whose input couldn't start plays it on again.
    case stoppedAtPlay

    /// Where and when a click played on started.
    public struct Start: Equatable, Sendable {
        /// The song frame it counts from.
        let frame: Double
        /// When, in seconds of a clock the caller keeps.
        let since: TimeInterval

        /// The song frame it is at, `now`, at `speed`, `rate` frames a
        /// second.
        func frame(at now: TimeInterval, speed: Double, rate: Double) -> Double {
            frame + (now - since) * rate * speed
        }
    }

    /// Whether the song's callback plays it on: the player's control's
    /// flag (``PracticePlayer/isClickPlayedOn``), true only while it is
    /// played on over the paused song. False from Play, whose own change
    /// of the control hands it over, though the callback clicks on until
    /// the song comes in.
    public var isPlayedOn: Bool {
        if case .playingOn = self { true } else { false }
    }

    /// The song frame the click heard is at, `now`, the song at
    /// `position` and playing or not, at `speed` and `rate` frames a
    /// second, for the beat lights: the click's played on while paused,
    /// and after Play, until the song's own click takes over from it; else
    /// the song's as it plays. Nil while paused with none played on.
    public func frameHeard(
        songAt position: Int, isPlaying: Bool, at now: TimeInterval, speed: Double, rate: Double
    ) -> Int? {
        if let start { return Int(start.frame(at: now, speed: speed, rate: rate)) }
        return isPlaying ? position : nil
    }

    /// Where a click played on, or handing over, started; nil with none.
    private var start: Start? {
        switch self {
        case .notPlayedOn, .stoppedAtPlay: nil
        case .playingOn(let start), .handingOver(let start): start
        }
    }
}

/// How the click played on changes, as the person and the song change it.
extension PlayedOnCount {
    /// Plays it on, `now`, from song frame `frame`, where the song is
    /// paused; one played on or handing over already goes on as it is.
    public mutating func playOn(from frame: Int, at now: TimeInterval) {
        guard case .notPlayedOn = self else { return }
        self = .playingOn(Start(frame: Double(frame), since: now))
    }

    /// Stops playing it on while the song is paused. One handing over,
    /// the song playing, goes on until the song comes in.
    public mutating func stop() {
        if isPlayedOn { self = .notPlayedOn }
    }

    /// Play, in the same change of the player's control as the song
    /// starts: one played on hands over to the song's own.
    public mutating func handOver() {
        if case .playingOn(let start) = self { self = .handingOver(start) }
    }

    /// Play, over one played on but held silent, which was never heard,
    /// or with a count-in, for which the song's callback stops it: it
    /// stops, kept only for a run whose input couldn't start.
    public mutating func stopAtPlay() {
        if isPlayedOn { self = .stoppedAtPlay }
    }

    /// The input of Record, or of a run, couldn't start, `now`, the song at
    /// song frame `frame`: what Play began is undone, so one handing over
    /// or stopped by it plays on again from where the song stands. One
    /// still played on, Play never pressed, goes on as it is.
    public mutating func playOnAgain(from frame: Int, at now: TimeInterval) {
        switch self {
        case .handingOver, .stoppedAtPlay:
            self = .playingOn(Start(frame: Double(frame), since: now))
        case .notPlayedOn, .playingOn: break
        }
    }

    /// The player reports the click played on no longer heard, the
    /// song's own taking over: one handing over is done.
    public mutating func clickHandedOver() {
        if case .handingOver = self { self = .notPlayedOn }
    }

    /// The song paused: one handing over, or stopped at Play, is done.
    /// One still played on, as Record that couldn't start leaves it, goes
    /// on.
    public mutating func songPaused() {
        switch self {
        case .handingOver, .stoppedAtPlay: self = .notPlayedOn
        case .notPlayedOn, .playingOn: break
        }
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
        guard let start else { return }
        let counted = Start(frame: start.frame(at: now, speed: old, rate: rate), since: now)
        self = isPlayedOn ? .playingOn(counted) : .handingOver(counted)
    }

    /// One played on counts again from song frame `frame`, `now`.
    private mutating func countAgain(from frame: Int, at now: TimeInterval) {
        guard isPlayedOn else { return }
        self = .playingOn(Start(frame: Double(frame), since: now))
    }
}
