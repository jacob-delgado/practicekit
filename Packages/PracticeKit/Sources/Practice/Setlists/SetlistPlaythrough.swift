import Theory

/// A setlist played through, song by song: which song is on, and whether
/// it plays, counts down to the next, waits for the guitar to be changed
/// for it, or is over. The app opens the songs and runs the clock; this
/// says where the run goes.
public struct SetlistPlaythrough: Equatable, Sendable {
    /// Seconds between one song's end and the next song starting.
    public static let pause = 4

    /// Where the run is.
    public enum Phase: Equatable, Sendable {
        /// A song plays, or opens to play.
        case playing
        /// Seconds left before the next song starts.
        case countingDown(Int)
        /// The next song needs the guitar changed first ("Retune to Drop
        /// D, capo on 1"), so it waits for Play.
        case waitingToChange(String)
        /// The last song has played.
        case finished
        /// Stopped: it moves on no more.
        case ended
    }

    /// Each song's guitar, in setlist order; nil where it isn't known,
    /// which asks for no change.
    public let guitars: [GuitarSetup?]
    /// The song on: the one playing or played, which a countdown or a wait
    /// follows; while the first song waits, that song.
    public private(set) var index = 0
    /// Where the run is.
    public private(set) var phase = Phase.playing
    /// How many times a song has started, the same song again included:
    /// each is a song for the app to start.
    public private(set) var starts = 0
    /// The song that counts down or waits: the one after, or the first
    /// again.
    private var upcoming: Int?
    /// The guitar as the person has it: as the last song asked for.
    private var held: GuitarSetup

    /// A run through songs whose guitars are `guitars`, on a guitar in
    /// standard tuning without a capo; the first song waits for a change
    /// it needs.
    public init(guitars: [GuitarSetup?]) {
        self.guitars = guitars
        held = GuitarSetup()
        if let change = change(into: 0) {
            upcoming = 0
            phase = .waitingToChange(change)
        }
    }

    /// What the guitar needs changed before each of `guitars`, from the
    /// one before, or from standard tuning without a capo before the
    /// first; nil where nothing does.
    public static func changes(along guitars: [GuitarSetup?]) -> [String?] {
        var held = GuitarSetup()
        return guitars.map { asked in
            guard let asked else { return nil }
            defer { held = asked }
            return asked.change(from: held)
        }
    }

    /// The song that plays next, if any: after this one, or the first
    /// again.
    public var next: Int? {
        upcoming ?? (guitars.indices.contains(index + 1) ? index + 1 : nil)
    }

    /// What the guitar needs changed for the next song, if anything.
    public var changeForNext: String? { next.flatMap(change(into:)) }

    /// The guitar the song on asks for, or the one before it where it
    /// isn't known.
    public var guitar: GuitarSetup { held }

    /// Whether the next song waits to start: Play starts it.
    public var isAwaitingNext: Bool {
        switch phase {
        case .countingDown, .waitingToChange: true
        case .playing, .finished, .ended: false
        }
    }

    /// The song on played to its end: finish after the last, wait for a
    /// change the next needs, or count down to it.
    public mutating func songEnded() {
        guard phase == .playing else { return }
        guard let next = next else {
            phase = .finished
            return
        }
        upcoming = next
        phase = change(into: next).map(Phase.waitingToChange) ?? .countingDown(Self.pause)
    }

    /// A second of the countdown gone: the next song starts at its end.
    public mutating func tick() {
        guard case .countingDown(let left) = phase else { return }
        if left > 1 {
            phase = .countingDown(left - 1)
        } else {
            advance()
        }
    }

    /// Starts the next song now, counting down or waiting for the guitar.
    public mutating func playNextNow() {
        guard isAwaitingNext else { return }
        advance()
    }

    /// Moves on mid-song: to the next song now, or to wait for a change
    /// it needs.
    public mutating func playNext() {
        guard phase == .playing, let next else { return }
        upcoming = next
        if let change = change(into: next) {
            phase = .waitingToChange(change)
        } else {
            advance()
        }
    }

    /// Plays the setlist through again from its first song, once the
    /// guitar is changed back if it must be.
    public mutating func playAgain() {
        guard phase != .ended, !guitars.isEmpty else { return }
        upcoming = 0
        if let change = change(into: 0) {
            phase = .waitingToChange(change)
        } else {
            advance()
        }
    }

    /// Stops the run where it is, for good.
    public mutating func stop() {
        upcoming = nil
        phase = .ended
    }

    private mutating func advance() {
        guard let upcoming else { return }
        index = upcoming
        self.upcoming = nil
        held = guitars[index] ?? held
        phase = .playing
        starts += 1
    }

    private func change(into song: Int) -> String? {
        guard guitars.indices.contains(song), let asked = guitars[song] else { return nil }
        return asked.change(from: held)
    }
}
