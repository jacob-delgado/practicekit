import Theory

/// What was played of a song since the last run was marked, so a run is
/// credited with what it covered, not with the loop on as Clean or Miss is
/// pressed: looping the chorus, clearing the loop and pressing Clean is
/// the chorus's run, and thirty seconds of the intro isn't the whole
/// song's. The run covers the stretch played longest; with no loop, a
/// clean run is the whole song's only once the playing has covered most
/// of it, else the passage played's, as a plain loop's run. A miss with
/// no loop is the whole song's however far it got, since stopping is how
/// a run of the song is missed. Its tempo is the slowest played over that
/// stretch, it was played with the guitar off only if the guitar was
/// silent all along, and in the song's key only if Key never moved it,
/// not as each stands when Clean is pressed: over that
/// stretch's last pass, which starts again when the playing goes back to
/// where the pass began (a loop's start, or the song started again), so
/// slowing down to fix a passage, or checking the sound first, isn't the
/// run's.
public struct PlayedSinceLastRun: Equatable, Sendable {
    /// How much of the song, played with no loop, makes a run the whole
    /// song's: all but a long outro's fade, where Clean is pressed on the
    /// last chord, or a count-in; far more than a passage of it.
    public static let wholeSongShare = 0.75

    /// How long a stretch was played over, in seconds of the song, and
    /// how its last pass sounded.
    private struct Share: Equatable, Sendable {
        var stretch: PlayedStretch
        var seconds: Double
        /// Where the last pass began and how far it has played, in seconds
        /// of the song.
        var pass: ClosedRange<Double>
        var sound: PlayedSound

        /// Adds `later`, played over the same stretch after it on another
        /// player: its time, and its last pass as played on from this one's.
        mutating func follow(with later: Share, leeway: Double) {
            let seconds = seconds + later.seconds
            play(
                from: later.pass.lowerBound, to: later.pass.upperBound, sounding: later.sound,
                leeway: leeway)
            self.seconds = seconds
            stretch = later.stretch
        }

        /// Adds the song played from `start` to `end`, sounding as `sound`;
        /// a pass begun again where the last one began, or before, forgets
        /// how the last one sounded.
        mutating func play(
            from start: Double, to end: Double, sounding sound: PlayedSound, leeway: Double
        ) {
            seconds += end - start
            let wentBack = start < pass.upperBound - 0.5
            if wentBack, start <= pass.lowerBound + leeway {
                pass = start...end
                self.sound = sound
            } else {
                pass = pass.lowerBound...max(pass.upperBound, end)
                self.sound.add(sound)
            }
        }
    }

    private let songSeconds: Double
    private let leeway: Double
    private var shares: [Share] = []
    /// The parts of the song played with no loop, apart and in order.
    private var wholeSongPlayed: [ClosedRange<Double>] = []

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
        guard let most = mostPlayed else { return nil }
        guard case .wholeSong = most.stretch, rep == .clean else { return most.stretch }
        let heard = wholeSongPlayed.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
        if heard >= Self.wholeSongShare * songSeconds { return .wholeSong }
        guard let first = wholeSongPlayed.first, let last = wholeSongPlayed.last else { return nil }
        return .loop(LoopedPassage(seconds: first.lowerBound...last.upperBound, leeway: leeway))
    }

    /// How the run sounded: the last pass over the stretch played
    /// longest, which a run covers or, played with no loop, is a passage
    /// of; nil when nothing has been played.
    public var sound: PlayedSound? { mostPlayed?.sound }

    /// Notes the song played from `start` to `end`, in seconds of the
    /// song, over `stretch`, sounding as `sound`: time over the same
    /// stretch, or a plain loop it saves as a section, adds up, named as it
    /// is now.
    public mutating func played(
        from start: Double, to end: Double, over stretch: PlayedStretch, sounding sound: PlayedSound
    ) {
        guard end > start else { return }
        if let index = shares.firstIndex(where: {
            stretch.continues($0.stretch) || stretch.isSaved(from: $0.stretch)
        }) {
            shares[index].play(from: start, to: end, sounding: sound, leeway: leeway)
            shares[index].stretch = stretch
        } else {
            shares.append(
                Share(stretch: stretch, seconds: end - start, pass: start...end, sound: sound))
        }
        if case .wholeSong = stretch { addWholeSong(start...end) }
    }

    /// What was played on one player, then `later` on another, of the same
    /// song: as if played on one, `later` going on from it. Time over the
    /// same stretch adds up, and a pass `later` begins where this one's
    /// began starts it again, so a run marked after playing on the
    /// session's screen and then on the song's own page is credited with
    /// both.
    public func followed(by later: PlayedSinceLastRun) -> PlayedSinceLastRun {
        var both = self
        for share in later.shares {
            if let index = both.shares.firstIndex(where: {
                share.stretch.continues($0.stretch) || share.stretch.isSaved(from: $0.stretch)
            }) {
                both.shares[index].follow(with: share, leeway: leeway)
            } else {
                both.shares.append(share)
            }
        }
        for played in later.wholeSongPlayed { both.addWholeSong(played) }
        return both
    }

    /// Forgets what was played: a run was marked.
    public mutating func startAgain() {
        shares = []
        wholeSongPlayed = []
    }

    /// The stretch played longest.
    private var mostPlayed: Share? { shares.max(by: { $0.seconds < $1.seconds }) }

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

/// How the song sounded as it played: its slowest tempo, whether its
/// guitar part was heard at any moment, and whether Key moved it at any
/// moment.
public struct PlayedSound: Equatable, Sendable {
    /// The slowest the song played, in beats per minute; nil while its
    /// tempo isn't known.
    public private(set) var slowestBPM: Int?
    /// Whether the song's guitar part was heard at any moment.
    public private(set) var heardTheGuitar: Bool
    /// How far Key moved the song: none only if it played as recorded
    /// throughout, as a run partly in another key isn't the song in the
    /// band's key; else the last move heard.
    public private(set) var keyShift: KeyShift

    /// The song playing at `bpm`, nil when its tempo isn't known, with its
    /// guitar part `heard` or silent, moved `keyShift` from its key.
    public init(tempoBPM bpm: Int?, guitarHeard heard: Bool, keyShift: KeyShift = .none) {
        slowestBPM = bpm
        heardTheGuitar = heard
        self.keyShift = keyShift
    }

    /// Adds `other`, played after: the slower tempo, the guitar heard if
    /// it was in either, and the key moved if it was in either.
    mutating func add(_ other: PlayedSound) {
        if let bpm = other.slowestBPM { slowestBPM = min(slowestBPM ?? bpm, bpm) }
        heardTheGuitar = heardTheGuitar || other.heardTheGuitar
        if other.keyShift != .none { keyShift = other.keyShift }
    }
}
