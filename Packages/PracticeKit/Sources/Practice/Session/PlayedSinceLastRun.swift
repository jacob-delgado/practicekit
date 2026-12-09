/// What was played of a song since the last run was marked, so a run is
/// credited with what it covered, not with the loop on as Clean or Miss is
/// pressed: looping the chorus, clearing the loop and pressing Clean is
/// the chorus's run, and thirty seconds of the intro isn't the whole
/// song's. The run covers the stretch played longest; with no loop, a
/// clean run is the whole song's only once the playing has covered most
/// of it, else the passage played's, as a plain loop's run. A miss with
/// no loop is the whole song's however far it got, since stopping is how
/// a run of the song is missed. Its tempo is the slowest played, and it
/// was played with the guitar off only if the guitar was silent all along,
/// not as either stands when Clean is pressed.
public struct PlayedSinceLastRun: Equatable, Sendable {
    /// How much of the song, played with no loop, makes a run the whole
    /// song's: all but a long outro's fade, where Clean is pressed on the
    /// last chord, or a count-in; far more than a passage of it.
    public static let wholeSongShare = 0.75

    /// How long a stretch was played over, in seconds of the song.
    private struct Share: Equatable, Sendable {
        var stretch: PlayedStretch
        var seconds: Double
    }

    private let songSeconds: Double
    private let leeway: Double
    private var shares: [Share] = []
    /// The parts of the song played with no loop, apart and in order.
    private var wholeSongPlayed: [ClosedRange<Double>] = []
    /// The slowest the song played, in beats per minute; nil while its
    /// tempo isn't known.
    public private(set) var slowestBPM: Int?
    /// Whether the song's guitar part was heard at any moment played.
    public private(set) var heardTheGuitar = false

    /// Nothing played yet of a song `songSeconds` long, whose passages
    /// are the same while each edge moves less than `leeway` seconds.
    public init(songSeconds: Double, leeway: Double) {
        self.songSeconds = songSeconds
        self.leeway = leeway
    }

    /// What a run marked `rep` covered, from the playing since the last
    /// was marked; nil when nothing has been played, which leaves it to
    /// the loop on now.
    public func covered(by rep: Rep) -> PlayedStretch? {
        guard let most = shares.max(by: { $0.seconds < $1.seconds }) else { return nil }
        guard case .wholeSong = most.stretch, rep == .clean else { return most.stretch }
        let heard = wholeSongPlayed.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
        if heard >= Self.wholeSongShare * songSeconds { return .wholeSong }
        guard let first = wholeSongPlayed.first, let last = wholeSongPlayed.last else { return nil }
        return .loop(LoopedPassage(seconds: first.lowerBound...last.upperBound, leeway: leeway))
    }

    /// Notes the song played from `start` to `end`, in seconds of the
    /// song, over `stretch`: time over the same stretch, or a plain loop
    /// it saves as a section, adds up, named as it is now.
    public mutating func played(from start: Double, to end: Double, over stretch: PlayedStretch) {
        guard end > start else { return }
        if let index = shares.firstIndex(where: {
            stretch.continues($0.stretch) || stretch.isSaved(from: $0.stretch)
        }) {
            shares[index].seconds += end - start
            shares[index].stretch = stretch
        } else {
            shares.append(Share(stretch: stretch, seconds: end - start))
        }
        if case .wholeSong = stretch { addWholeSong(start...end) }
    }

    /// Notes the song playing at `bpm`, nil when its tempo isn't known,
    /// with its guitar part `heard` or silent.
    public mutating func noteSound(tempoBPM bpm: Int?, guitarHeard heard: Bool) {
        if let bpm { slowestBPM = min(slowestBPM ?? bpm, bpm) }
        heardTheGuitar = heardTheGuitar || heard
    }

    /// Forgets what was played: a run was marked.
    public mutating func startAgain() {
        shares = []
        wholeSongPlayed = []
        slowestBPM = nil
        heardTheGuitar = false
    }

    /// Adds `played` to the parts played with no loop, joining it to any
    /// it overlaps or follows within a moment, as the player's position
    /// read thirty times a second does.
    private mutating func addWholeSong(_ played: ClosedRange<Double>) {
        let parts = (wholeSongPlayed + [played]).sorted { $0.lowerBound < $1.lowerBound }
        var joined: [ClosedRange<Double>] = []
        for part in parts {
            if let last = joined.last, part.lowerBound <= last.upperBound + 0.25 {
                joined[joined.count - 1] = last.lowerBound...max(last.upperBound, part.upperBound)
            } else {
                joined.append(part)
            }
        }
        wholeSongPlayed = joined
    }
}
