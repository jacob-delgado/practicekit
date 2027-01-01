/// A song's tempo: what was found in its recording, on import or, failing
/// that, from its beats as it first opens, and what a person confirmed
/// it is. History keeps a song's runs as speeds, shares of its
/// full speed, which read as BPM here, so a correction changes one fact
/// and every run reads anew from it.
public struct SongTempo: Hashable, Sendable {
    /// The tempo found in the recording, in BPM; nil when none was.
    public var foundBPM: Double?
    /// The tempo a person confirmed, in BPM; nil until one does.
    public var confirmedBPM: Double?

    /// A song's tempo, as given: none, until one is found.
    public init(foundBPM: Double? = nil, confirmedBPM: Double? = nil) {
        self.foundBPM = foundBPM
        self.confirmedBPM = confirmedBPM
    }

    /// The song's full speed, in BPM as found or confirmed: the tempo
    /// confirmed, or else the one found.
    public var bpm: Double? { confirmedBPM ?? foundBPM }

    /// The full speed in whole BPM, as a run at full speed reads: the base
    /// every speed reads against and every BPM is kept against, as the
    /// player's stops are, so a BPM shown is the BPM kept and read back.
    /// Nil with no tempo yet, or one that rounds to none.
    public var fullSpeedBPM: Int? {
        guard let bpm, bpm > 0, let full = Int(exactly: bpm.rounded()), full > 0 else {
            return nil
        }
        return full
    }

    /// Whether a person confirmed the tempo.
    public var isConfirmed: Bool { confirmedBPM != nil }

    /// What `speed`, a share of full speed, reads as: the BPM rounded, a
    /// half up, but never full speed below a speed of 1, so a run short
    /// of it isn't shown as a clean run at full speed. A BPM a millionth
    /// off a half, as binary arithmetic leaves 35% of 90, reads as the
    /// half. Nil with no tempo yet, as the run keeps its speed until one
    /// is known.
    public func bpm(atSpeed speed: Double) -> Int? {
        let millionths = 1_000_000.0
        guard let fullSpeedBPM, speed > 0,
            let bpm = Int(
                exactly: ((Double(fullSpeedBPM) * speed * millionths).rounded() / millionths)
                    .rounded())
        else { return nil }
        return speed < PracticeMethod.fullSpeed ? min(bpm, fullSpeedBPM - 1) : bpm
    }

    /// The speed `bpm` is played at, as a share of full speed: what a run
    /// or a goal read at `bpm` keeps, and reads back as. Nil with no tempo
    /// yet.
    public func speed(ofBPM bpm: Double) -> Double? {
        guard let fullSpeedBPM, bpm > 0 else { return nil }
        return bpm / Double(fullSpeedBPM)
    }
}

/// The tempo of a rep, as it was played: a song's at a speed, a share of
/// its full speed, the click alone on it included; a scale's, a change's
/// or the warm-up's at its metronome's BPM; or none measured.
public enum RepTempo: Hashable, Sendable {
    /// A song played at `speed`, a share of its full speed.
    case song(speed: Double)
    /// Played to the metronome at `bpm`, with no song.
    case metronome(bpm: Int)
    /// No tempo measured.
    case unmeasured
}

extension RepTempo {
    /// A run at `bpm` in a step of `kind` on a song at `tempo`, as the
    /// journal keeps it: in a step that plays a song, its share of the
    /// song's full speed, unmeasured while the song has no tempo; in any
    /// other, the metronome's BPM. Unmeasured with no BPM.
    public static func played(
        atBPM bpm: Int?, by kind: StepKind, on tempo: SongTempo?
    )
        -> RepTempo
    {
        guard let bpm else { return .unmeasured }
        guard kind.playsSong else { return .metronome(bpm: bpm) }
        return tempo?.speed(ofBPM: Double(bpm)).map { .song(speed: $0) } ?? .unmeasured
    }
}

/// The tempo a goal aims at: a song's or a section's as a speed, a share
/// of the song's full speed, which reads as a BPM as its runs do; a
/// scale's or a chord change's as its metronome's BPM.
public enum TempoTarget: Hashable, Sendable {
    /// A share of the song's full speed.
    case speed(Double)
    /// The metronome's BPM.
    case bpm(Int)
}

extension TempoTarget {
    /// A goal of `bpm` on `item`, as the journal keeps it: on a song or a
    /// part of one, its share of the song's full speed at `songTempo`,
    /// none while the song has no tempo; on a scale or a chord change, the
    /// metronome's BPM.
    public static func aimed(
        atBPM bpm: Int, on item: PracticeItem, songTempo: SongTempo?
    )
        -> TempoTarget?
    {
        switch item {
        case .song, .section: songTempo?.speed(ofBPM: Double(bpm)).map(TempoTarget.speed)
        case .scale, .change: .bpm(bpm)
        }
    }

    /// Whether a run at `run` reaches it on a song at `tempo`, as the
    /// person reads both: a song's run by its BPM as shown against the
    /// target's (``SongTempo/bpm(atSpeed:)``), or by its share on a song
    /// with no tempo yet; a metronome's run by its BPM. A run of another
    /// kind, or unmeasured, never does.
    public func isReached(by run: RepTempo, on tempo: SongTempo?) -> Bool {
        switch (self, run) {
        case (.speed(let target), .song(let played)):
            guard let tempo, let shown = tempo.bpm(atSpeed: played),
                let aimed = tempo.bpm(atSpeed: target)
            else { return played >= target }
            return shown >= aimed
        case (.bpm(let target), .metronome(let played)): return played >= target
        case (.speed, _), (.bpm, _): return false
        }
    }
}

/// What a tempo goal is typed in: BPM, or a percent of full speed on a
/// song or a part of one whose song has no tempo yet, which is the share
/// the journal keeps and reads as a BPM once the song has a tempo.
public enum TempoGoalUnit: Hashable, Sendable {
    /// BPM: a song's, read at its tempo, or a drill's metronome's.
    case bpm
    /// A percent of the song's full speed.
    case percentOfFullSpeed

    /// The unit a goal on `item` is typed in, its song at `songTempo`.
    public init(on item: PracticeItem, songTempo: SongTempo?) {
        switch item {
        case .song, .section: self = songTempo?.fullSpeedBPM == nil ? .percentOfFullSpeed : .bpm
        case .scale, .change: self = .bpm
        }
    }

    /// A goal of `number` in this unit on `item`, its song at
    /// `songTempo`, as the journal keeps it; nil where the unit doesn't
    /// fit, a percent on a drill or BPM on a song with no tempo.
    public func target(
        _ number: Int, on item: PracticeItem, songTempo: SongTempo?
    )
        -> TempoTarget?
    {
        switch (self, item) {
        case (.bpm, _): TempoTarget.aimed(atBPM: number, on: item, songTempo: songTempo)
        case (.percentOfFullSpeed, .song), (.percentOfFullSpeed, .section):
            .speed(Double(number) / 100)
        case (.percentOfFullSpeed, .scale), (.percentOfFullSpeed, .change): nil
        }
    }
}
