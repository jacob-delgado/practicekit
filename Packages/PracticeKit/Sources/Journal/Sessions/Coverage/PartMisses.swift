import Foundation
import PracticeVocabulary

/// A song's parts, for counting its misses in each.
public struct PartsOfSong: Sendable {
    /// One part of the song: its section.
    public struct Section: Sendable {
        /// The section's identity.
        public let id: SectionID
        /// Where it starts and ends in the song, in seconds.
        public let seconds: ClosedRange<Double>

        /// The section `id`, over `seconds` of the song.
        public init(id: SectionID, seconds: ClosedRange<Double>) {
            self.id = id
            self.seconds = seconds
        }
    }

    /// The song.
    public let song: SongID
    /// Its sections, in the song's order.
    public let sections: [Section]
    /// Clean runs in a row over a part that fix it: the misses before
    /// them no longer count.
    public let cleanToPass: Int

    /// The parts of `song`, its `sections` in its order, each fixed by
    /// `cleanToPass` clean in a row.
    public init(song: SongID, sections: [Section], cleanToPass: Int) {
        self.song = song
        self.sections = sections
        self.cleanToPass = cleanToPass
    }
}

extension Journal {
    /// `person`'s misses on the day of `date` in each part of `song`, by
    /// the part's identity, since the part last passed: the runs missed
    /// over a section of it, or over a loop inside one, in the finished
    /// sessions on the song that count for the day, wherever they began,
    /// and in `session`, the one under way, when it is on the song; and
    /// the run throughs of the song that slipped in a part, in the review
    /// steps of the same sessions, whatever song each is on. Clean in a
    /// row enough times over a part, or over the whole song, fixes the
    /// part: its misses before then don't count.
    public func missesByPart(
        _ song: PartsOfSong, for person: Person, onDayOf date: Date,
        alsoIn session: PracticeSession? = nil, calendar: Calendar = .current
    ) throws -> [SectionID: Int] {
        let today = DayNumber(date, in: calendar).rawValue
        var played = try context.fetch(
            SessionsWanted(of: person, days: today..<today + 1).oldestFirst())
        if let session, !played.contains(where: { $0.id == session.id }) { played.append(session) }
        var runs: [PartRun] = []
        for (number, stretch) in stretches(in: played.filter { $0.songID == song.song })
            .enumerated()
        {
            guard let over = song.over(stretch) else { continue }
            runs += stretch.reps.map {
                PartRun(at: $0.playedAt, over: over, isClean: $0.isClean, stretch: number)
            }
        }
        let reviews = played.flatMap(\.orderedSteps).filter {
            $0.step == .review && $0.reviewedSong?.songID == song.song
        }
        for run in reviews.compactMap(\.runThrough?.run) {
            guard let part = run.slippedIn else { continue }
            runs.append(
                PartRun(
                    at: run.playedAt, over: .part(part.id, seconds: nil), isClean: false,
                    stretch: -1))
        }
        return song.missesSinceEachPassed(runs.sorted { $0.at < $1.at })
    }
}

/// A run of the song, as it bears on its parts.
private struct PartRun {
    /// What of the song a run is over.
    enum Over: Equatable {
        /// The whole of the part with this identity, played over
        /// `seconds` when they are known, a bar before and after it
        /// perhaps.
        case part(SectionID, seconds: ClosedRange<Double>?)
        /// A loop over `seconds`, in the part with identity `part`, the
        /// part practiced there (``SongSections/section(practicedOver:)``).
        case loop(seconds: ClosedRange<Double>, inPart: SectionID?)
        /// The whole song.
        case wholeSong
    }

    let at: Date
    let over: Over
    let isClean: Bool
    /// The stretch of runs it was one of, played one after another over
    /// the same: clean in a row counts only within one, as the coach
    /// counts it.
    let stretch: Int
}

extension PartsOfSong {
    /// Its sections, as the song's (``SongSections``), to ask which a run
    /// is over.
    private var songSections: SongSections {
        SongSections(
            sections.map {
                SongSection(
                    id: $0.id, name: "", start: $0.seconds.lowerBound, end: $0.seconds.upperBound)
            })
    }

    /// What of the song `stretch`'s runs were over, as they bear on its
    /// parts; nil for what bears on none. A loop is in the part practiced
    /// over all of it: the innermost holding it whole, so a loop over
    /// most of the chorus is in the chorus, not in a hard bar its middle
    /// falls in.
    fileprivate func over(_ stretch: CoveredReps) -> PartRun.Over? {
        switch stretch.coverage {
        case .section(let id, _):
            return .part(id, seconds: stretch.loop?.seconds)
        case .loop:
            guard let seconds = stretch.loop?.seconds else { return nil }
            return .loop(
                seconds: seconds, inPart: songSections.section(practicedOver: seconds)?.id)
        case .wholeSong:
            return .wholeSong
        case .clickAlone, nil:
            return nil
        }
    }

    /// The parts a clean run over `over` plays all of: the part it is
    /// over, and each part lying wholly in what it played, as a hard bar
    /// lies in a chorus played whole.
    private func playedWhole(by over: PartRun.Over) -> Set<SectionID> {
        let played: ClosedRange<Double>?
        var parts = Set<SectionID>()
        switch over {
        case .part(let id, let seconds):
            parts.insert(id)
            played = seconds ?? sections.first { $0.id == id }?.seconds
        case .loop(let seconds, _):
            played = seconds
        case .wholeSong:
            played = nil
            parts.formUnion(sections.map(\.id))
        }
        guard let played else { return parts }
        return parts.union(songSections.all.filter { $0.isPlayedWhole(by: played) }.map(\.id))
    }

    /// Each part's misses in `runs`, in the order played, since it last
    /// passed: clean in a row enough times over all of it, over it alone,
    /// over a stretch holding it, or over the whole song, in one stretch.
    /// A miss in a whole run says no part, and a miss on a loop is in the
    /// part it lies in; a clean run of a loop inside a part isn't the
    /// whole part, so it passes nothing.
    fileprivate func missesSinceEachPassed(_ runs: [PartRun]) -> [SectionID: Int] {
        var misses: [SectionID: Int] = [:]
        var cleanInARow = 0
        var stretch: Int?
        for run in runs {
            if run.stretch != stretch || run.stretch < 0 { cleanInARow = 0 }
            stretch = run.stretch
            guard run.isClean else {
                cleanInARow = 0
                switch run.over {
                case .part(let id, _), .loop(_, inPart: .some(let id)): misses[id, default: 0] += 1
                case .loop(_, inPart: nil), .wholeSong: break
                }
                continue
            }
            cleanInARow += 1
            guard cleanInARow >= cleanToPass else { continue }
            if run.over == .wholeSong {
                misses.removeAll()
            } else {
                for part in playedWhole(by: run.over) { misses[part] = nil }
            }
        }
        return misses
    }
}
