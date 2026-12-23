import Foundation
import PracticeVocabulary

/// A run through a review kept, as the day folds read it: the song its
/// step reviewed, which may be another than its session's, and the day
/// its session counts for.
public struct RunFacts: Hashable, Sendable {
    /// The song the review played.
    public var song: SongID
    /// The day its session counts for.
    public var day: DayNumber

    /// A run through `song` in a session counting for `day`.
    public init(song: SongID, day: DayNumber) {
        self.song = song
        self.day = day
    }
}

/// A day's first cold run of a whole song with a speed, as its summary
/// keeps it.
public struct DayColdRun: Equatable, Sendable {
    /// The speed it was played at, a share of full speed.
    public var speed: Double
    /// Whether it was clean.
    public var isClean: Bool
    /// Whether the song's guitar part was left out.
    public var isGuitarOff: Bool
    /// Whether Key moved the song.
    public var isKeyShifted: Bool

    /// A cold run at `speed`, clean or not, with the guitar off or not,
    /// shifted in key or not.
    public init(speed: Double, isClean: Bool, isGuitarOff: Bool, isKeyShifted: Bool) {
        self.speed = speed
        self.isClean = isClean
        self.isGuitarOff = isGuitarOff
        self.isKeyShifted = isKeyShifted
    }
}

/// One song's practice on one day, folded from a person's ended sessions
/// that day (``DaySummaryFold``). Every speed is a share of full speed.
public struct SongDayFacts: Equatable, Sendable {
    /// Whether a rep was marked in a step that plays the session's song.
    public var practiced = false
    /// Whether a run through the song was kept, in any session.
    public var ranThrough = false
    /// The fastest of the day's held runs.
    public var heldSpeed: Double?
    /// The fastest clean warm rep of the whole song.
    public var fastestSpeed: Double?
    /// The fastest clean rep of the whole song, its cold run included.
    public var bestSpeed: Double?
    /// The day's first cold run of the whole song with a speed.
    public var coldRun: DayColdRun?
    /// Whether a cold run was played over a section or a loop, and none
    /// over the whole song.
    public var coldRanOverAPart = false
    /// Whether a step that plays the session's song passed.
    public var passed = false
    /// The speed it was last played at, in the day's newest session with
    /// one.
    public var lastSpeed: Double?

    /// A day with these facts; none practiced or run through by default.
    public init(
        practiced: Bool = false, ranThrough: Bool = false, heldSpeed: Double? = nil,
        fastestSpeed: Double? = nil, bestSpeed: Double? = nil, coldRun: DayColdRun? = nil,
        coldRanOverAPart: Bool = false, passed: Bool = false, lastSpeed: Double? = nil
    ) {
        self.practiced = practiced
        self.ranThrough = ranThrough
        self.heldSpeed = heldSpeed
        self.fastestSpeed = fastestSpeed
        self.bestSpeed = bestSpeed
        self.coldRun = coldRun
        self.coldRanOverAPart = coldRanOverAPart
        self.passed = passed
        self.lastSpeed = lastSpeed
    }
}

/// One section's practice on one day: the three speeds of its stretches,
/// at least one of them.
public struct SectionDayFacts: Equatable, Sendable {
    /// The fastest of the day's held runs over it.
    public var heldSpeed: Double?
    /// Its fastest clean warm rep.
    public var fastestSpeed: Double?
    /// Its fastest clean rep, a cold run included.
    public var bestSpeed: Double?

    /// A section's day at these speeds.
    public init(heldSpeed: Double? = nil, fastestSpeed: Double? = nil, bestSpeed: Double? = nil) {
        self.heldSpeed = heldSpeed
        self.fastestSpeed = fastestSpeed
        self.bestSpeed = bestSpeed
    }
}

/// A song's day: the key of its summary, with the person whose it is.
public struct SongDayKey: Hashable, Sendable {
    /// The song.
    public var song: SongID
    /// The day.
    public var day: DayNumber

    /// `song` on `day`.
    public init(song: SongID, day: DayNumber) {
        self.song = song
        self.day = day
    }
}

/// A section's day: the key of its summary, with the person whose it is.
public struct SectionDayKey: Hashable, Sendable {
    /// The song.
    public var song: SongID
    /// The section, by identity.
    public var section: SectionID
    /// The day.
    public var day: DayNumber

    /// `section` of `song` on `day`.
    public init(song: SongID, section: SectionID, day: DayNumber) {
        self.song = song
        self.section = section
        self.day = day
    }
}

/// A person's days, song by song and section by section: what the fold
/// gives, and what their summaries keep.
public struct DaySummaries: Equatable, Sendable {
    /// Each song's days.
    public var songs: [SongDayKey: SongDayFacts]
    /// Each section's days.
    public var sections: [SectionDayKey: SectionDayFacts]

    /// `songs` and `sections`; none by default.
    public init(
        songs: [SongDayKey: SongDayFacts] = [:], sections: [SectionDayKey: SectionDayFacts] = [:]
    ) {
        self.songs = songs
        self.sections = sections
    }
}

/// The one fold of the day summaries: total, with no throw, no
/// precondition, no calendar and no section's name, over value copies of
/// the stored fields of a person's ended sessions.
public enum DaySummaryFold {
    /// The summaries of `sessions` and the runs through kept in them,
    /// `runs`: a song's day for each song practiced in its own session's
    /// steps or run through, and a section's for each section with a
    /// speed, with `inARow` clean warm reps in a row a held run. Each
    /// day's sessions are taken by their start, and their reps in the
    /// order played.
    public static func fold(
        _ sessions: [SessionFacts], runs: [RunFacts], inARow: Int
    ) -> DaySummaries {
        var summaries = DaySummaries()
        let byDay = Dictionary(grouping: sessions) { session in
            session.song.map { SongDayKey(song: $0, day: session.day) }
        }
        for (key, sessions) in byDay {
            guard let key else { continue }
            let ordered = sessions.sorted {
                ($0.startedAt, $0.id.uuidString) < ($1.startedAt, $1.id.uuidString)
            }
            let facts = SongDayFacts(ordered, inARow: inARow)
            if facts.practiced { summaries.songs[key] = facts }
            summaries.sections.merge(sectionDays(of: ordered, inARow: inARow)) { $1 }
        }
        for run in runs {
            summaries.songs[SongDayKey(song: run.song, day: run.day), default: SongDayFacts()]
                .ranThrough = true
        }
        return summaries
    }

    /// Each section's day in `sessions`, one song's on one day.
    private static func sectionDays(
        of sessions: [SessionFacts], inARow: Int
    ) -> [SectionDayKey: SectionDayFacts] {
        var days: [SectionDayKey: SectionDayFacts] = [:]
        func key(_ line: LineSpeed, of song: SongID) -> SectionDayKey? {
            line.section.map { SectionDayKey(song: song, section: $0, day: line.day) }
        }
        for session in sessions {
            guard let song = session.song else { continue }
            for held in session.heldSpeeds(inARow: inARow) {
                guard let key = key(held, of: song) else { continue }
                days[key, default: SectionDayFacts()].heldSpeed.keepFastest(held.speed)
            }
            for played in session.cleanSpeeds {
                guard let key = key(played, of: song) else { continue }
                days[key, default: SectionDayFacts()].fastestSpeed.keepFastest(played.speed)
            }
            for best in session.bestSpeeds {
                guard let key = key(best, of: song) else { continue }
                days[key, default: SectionDayFacts()].bestSpeed.keepFastest(best.speed)
            }
        }
        return days
    }
}

extension SongDayFacts {
    /// The day of `sessions`, one song's, in the order they began.
    fileprivate init(_ sessions: [SessionFacts], inARow: Int) {
        let steps = sessions.flatMap(\.songSteps)
        self.init(practiced: steps.contains { !$0.reps.isEmpty })
        for session in sessions {
            for held in session.heldSpeeds(inARow: inARow) where held.section == nil {
                heldSpeed.keepFastest(held.speed)
            }
            for played in session.cleanSpeeds where played.section == nil {
                fastestSpeed.keepFastest(played.speed)
            }
            for best in session.bestSpeeds where best.section == nil {
                bestSpeed.keepFastest(best.speed)
            }
        }
        coldRun = sessions.lazy.compactMap(\.wholeSongColdRun).compactMap(DayColdRun.init).first
        let over = sessions.map(\.coldRunsOver)
        coldRanOverAPart = over.contains { $0.aPart } && !over.contains { $0.wholeSong }
        passed = steps.contains { $0.passed(inARow: inARow) }
        lastSpeed = sessions.reversed().lazy.compactMap(\.lastSpeed).first
    }
}

extension DayColdRun {
    /// `rep`, a cold run, as a day keeps it; nil for one with no speed.
    fileprivate init?(_ rep: RepFacts) {
        guard let speed = rep.speed else { return nil }
        self.init(
            speed: speed, isClean: rep.isClean, isGuitarOff: rep.isGuitarOff,
            isKeyShifted: rep.keyShiftSemitones != 0)
    }
}

extension Double? {
    /// Keeps `speed` when it is faster than the one kept, or none is.
    fileprivate mutating func keepFastest(_ speed: Double) {
        self = Swift.max(self ?? speed, speed)
    }
}
