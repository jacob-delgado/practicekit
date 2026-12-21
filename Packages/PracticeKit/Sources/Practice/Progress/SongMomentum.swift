import PracticeVocabulary

/// Whether the song chosen on Today has got better over its last practice
/// days (docs/design.md, *Today*): Today says "Not moving yet" for a stuck
/// one, with the way back up.
public enum SongMomentum: Equatable, Sendable {
    /// Not worked out: no song chosen, or its practice couldn't be read.
    case unread
    /// Getting better, or not practiced long enough to say otherwise.
    case moving
    /// Its last practice days went without getting better: no faster than
    /// the tempo it is stuck at, the whole song's or a section's; or, with
    /// no tempo recorded, without a pass.
    case stuck(StuckTempo?)

    /// The song's momentum by `verdict`, its best clean tempo day by day,
    /// a section named by `sectionNames` by its id; with no tempo to go
    /// by, by whether a song step passed on each day, `passedByDay`,
    /// oldest first.
    public init(
        _ verdict: PracticeProgress.TempoVerdict, passedByDay: [Bool],
        sectionNames: [SectionID: String], rules: PracticeRules
    ) {
        switch verdict {
        case .notMoving(let bpm, let section):
            let stuck = section.map { StuckTempo.Section(id: $0, name: sectionNames[$0] ?? "") }
            self = .stuck(StuckTempo(bpm: bpm, section: stuck))
        case .moving: self = .moving
        case .unknown:
            self =
                PracticeProgress.isStuck(passedByDay: passedByDay, rules: rules)
                ? .stuck(nil) : .moving
        }
    }

    /// Whether the song is stuck.
    public var isStuck: Bool {
        if case .stuck = self { true } else { false }
    }

    /// The tempo it is stuck at, when it was stuck by its tempo rather
    /// than by passes.
    public var stuckTempo: StuckTempo? {
        if case .stuck(let tempo) = self { tempo } else { nil }
    }
}

/// The clean tempo a stuck song hasn't got past: the whole song's, or a
/// section's played on its own.
public struct StuckTempo: Equatable, Sendable {
    /// A section of the song, by its id and its name.
    public struct Section: Equatable, Sendable {
        /// The section's identity.
        public let id: SectionID
        /// Its name.
        public let name: String

        /// The section `id`, called `name`.
        public init(id: SectionID, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// The tempo, in BPM.
    public let bpm: Int
    /// The section stuck, nil for the whole song.
    public let section: Section?

    /// Stuck at `bpm`, over `section` or the whole song.
    public init(bpm: Int, section: Section?) {
        self.bpm = bpm
        self.section = section
    }
}
