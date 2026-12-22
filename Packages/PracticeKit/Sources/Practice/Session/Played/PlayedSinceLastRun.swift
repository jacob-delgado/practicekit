import Theory

/// What was played of a song since the last run was marked, so a run is
/// credited with what it covered, not with the loop on as Clean or Miss is
/// pressed: looping the chorus, clearing the loop and pressing Clean is
/// the chorus's run, and thirty seconds of the intro isn't the whole
/// song's. The run covers the stretch of the last pass played through (a
/// loop from its start to its end, or most of the song with no loop), so
/// listening to the song through, then one pass of the chorus, is the
/// chorus's run; with no pass played through, the stretch played
/// longest. With no loop, a clean run is the whole song's only once the
/// playing has covered most of it, else the passage played's, as a plain
/// loop's run. A miss with
/// no loop is the whole song's however far it got, since stopping is how
/// a run of the song is missed. Its tempo is the slowest played over that
/// stretch, it was played with the guitar off only if the guitar was
/// silent all along, and in the band's key only if Key never moved it off,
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

        /// Whether the last pass played the stretch through: a loop from its
        /// start to its end, or most of a song `songSeconds` long with no
        /// loop.
        func passIsThrough(ofSong songSeconds: Double, leeway: Double) -> Bool {
            switch stretch {
            case .wholeSong:
                pass.upperBound - pass.lowerBound >= wholeSongShare * songSeconds
            case .section(_, _, let loop):
                pass.lowerBound <= loop.lowerBound + leeway
                    && pass.upperBound >= loop.upperBound - leeway
            case .loop(let passage):
                pass.lowerBound <= passage.seconds.lowerBound + leeway
                    && pass.upperBound >= passage.seconds.upperBound - leeway
            }
        }

        /// Adds `later`, played over the same stretch after it on another
        /// player: its time, and its last pass as played on from this one's.
        mutating func follow(with later: Share, leeway: Double) {
            let total = seconds + later.seconds
            play(
                from: later.pass.lowerBound, to: later.pass.upperBound, sounding: later.sound,
                leeway: leeway)
            seconds = total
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
    /// Which of `shares` had the last pass played through.
    private var lastThrough: Int?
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
        guard let most = runsStretch else { return nil }
        guard case .wholeSong = most.stretch, rep == .clean else { return most.stretch }
        if coversTheWholeSong { return .wholeSong }
        guard let first = wholeSongPlayed.first, let last = wholeSongPlayed.last else { return nil }
        return .loop(LoopedPassage(seconds: first.lowerBound...last.upperBound, leeway: leeway))
    }

    /// Whether a clean run played on with no loop from `start` seconds to
    /// the song's end can be the whole song's (``covered(by:)``): what was
    /// played with no loop since the last run, with the rest of the song
    /// from `start`, covers ``wholeSongShare`` of it.
    public func cleanRunCanBeTheWholeSong(playingOnFrom start: Double) -> Bool {
        var playedOn = self
        playedOn.addWholeSong(min(max(0, start), songSeconds)...songSeconds)
        return playedOn.coversTheWholeSong
    }

    /// Whether what was played with no loop covers ``wholeSongShare`` of
    /// the song.
    private var coversTheWholeSong: Bool {
        let heard = wholeSongPlayed.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
        return heard >= Self.wholeSongShare * songSeconds
    }

    /// How the run sounded: the last pass over the stretch the run
    /// covers or, played with no loop, is a passage of; nil when nothing
    /// has been played.
    public var sound: PlayedSound? { runsStretch?.sound }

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
            let wasThrough = isThrough(shares[index])
            shares[index].play(from: start, to: end, sounding: sound, leeway: leeway)
            shares[index].stretch = stretch
            if !wasThrough, isThrough(shares[index]) { lastThrough = index }
        } else {
            shares.append(
                Share(stretch: stretch, seconds: end - start, pass: start...end, sound: sound))
            if isThrough(shares[shares.count - 1]) { lastThrough = shares.count - 1 }
        }
        if case .wholeSong = stretch { addWholeSong(start...end) }
    }

    /// What was played on one player, then `later` on another, of the same
    /// song: as if played on one, `later` going on from it. Time over the
    /// same stretch adds up, and a pass `later` begins where this one's
    /// began starts it again, so a run marked after playing on the
    /// session's screen and then on the song's own page is credited with
    /// both. A pass played through on `later`, or finished there, came
    /// after any on this one.
    public func followed(by later: PlayedSinceLastRun) -> PlayedSinceLastRun {
        var both = self
        var finishedOnLater: Int?
        var laterThrough: Int?
        for (laterIndex, share) in later.shares.enumerated() {
            let index: Int
            if let found = both.shares.firstIndex(where: {
                share.stretch.continues($0.stretch) || share.stretch.isSaved(from: $0.stretch)
            }) {
                let wasThrough = both.isThrough(both.shares[found])
                both.shares[found].follow(with: share, leeway: leeway)
                if !wasThrough, both.isThrough(both.shares[found]) { finishedOnLater = found }
                index = found
            } else {
                both.shares.append(share)
                index = both.shares.count - 1
            }
            if laterIndex == later.lastThrough { laterThrough = index }
        }
        both.lastThrough = laterThrough ?? finishedOnLater ?? lastThrough
        for played in later.wholeSongPlayed { both.addWholeSong(played) }
        return both
    }

    /// Forgets what was played: a run was marked.
    public mutating func startAgain() {
        shares = []
        lastThrough = nil
        wholeSongPlayed = []
    }

    /// The stretch a run covers: the last pass played through's, else
    /// the stretch played longest.
    private var runsStretch: Share? {
        lastThrough.map { shares[$0] } ?? shares.max(by: { $0.seconds < $1.seconds })
    }

    /// Whether `share`'s last pass played its stretch through.
    private func isThrough(_ share: Share) -> Bool {
        share.passIsThrough(ofSong: songSeconds, leeway: leeway)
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

/// How the song sounded as it played: its slowest tempo, whether its
/// guitar part was heard at any moment, and whether Key moved it off the
/// band's key at any moment.
public struct PlayedSound: Equatable, Sendable {
    /// The slowest the song played, in beats per minute; nil while its
    /// tempo isn't known.
    public private(set) var slowestBPM: Int?
    /// Whether the song's guitar part was heard at any moment.
    public private(set) var heardTheGuitar: Bool
    /// How far Key moved the song: the last move off the band's key
    /// heard, as a run partly in another key isn't the song in the band's
    /// key, however it ends; with none, where Key was last heard.
    public private(set) var keyShift: KeyShift
    /// Whether Key moved the song off the band's key at any moment.
    private var wasOffTheBandsKey: Bool

    /// The song playing at `bpm`, nil when its tempo isn't known, with its
    /// guitar part `heard` or silent, moved `keyShift` from its key, on a
    /// guitar whose band's key is Key at `bandsKey`
    /// (``KeyShift/isTheBandsKey(matching:)``).
    public init(
        tempoBPM bpm: Int?, guitarHeard heard: Bool, keyShift: KeyShift = .none,
        bandsKey: KeyShift = .none
    ) {
        slowestBPM = bpm
        heardTheGuitar = heard
        self.keyShift = keyShift
        wasOffTheBandsKey = !keyShift.isTheBandsKey(matching: bandsKey)
    }

    /// Adds `other`, played after: the slower tempo, the guitar heard if
    /// it was in either, and off the band's key if either was.
    mutating func add(_ other: PlayedSound) {
        if let bpm = other.slowestBPM { slowestBPM = min(slowestBPM ?? bpm, bpm) }
        heardTheGuitar = heardTheGuitar || other.heardTheGuitar
        if other.wasOffTheBandsKey || !wasOffTheBandsKey { keyShift = other.keyShift }
        wasOffTheBandsKey = wasOffTheBandsKey || other.wasOffTheBandsKey
    }
}
