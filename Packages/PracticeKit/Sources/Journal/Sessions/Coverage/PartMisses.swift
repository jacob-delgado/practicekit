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
                PartRun(at: run.playedAt, over: .part(part.id), isClean: false, stretch: -1))
        }
        return song.missesSinceEachPassed(runs.sorted { $0.at < $1.at })
    }
}

/// A run of the song, as it bears on its parts.
private struct PartRun {
    /// What of the song a run is over.
    enum Over: Equatable {
        /// The whole of the part with this identity.
        case part(SectionID)
        /// A loop inside the part with this identity.
        case inside(SectionID)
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
    /// What of the song `stretch`'s runs were over, as they bear on its
    /// parts; nil for what bears on none. A loop is inside the part its
    /// middle is in: the innermost, where a part marked in another holds
    /// it too (``innermost(holding:)``).
    fileprivate func over(_ stretch: CoveredReps) -> PartRun.Over? {
        switch stretch.coverage {
        case .section(let id, _):
            return .part(id)
        case .loop:
            guard let seconds = stretch.loop?.seconds else { return nil }
            return innermost(holding: (seconds.lowerBound + seconds.upperBound) / 2)
                .map { .inside($0.id) }
        case .wholeSong:
            return .wholeSong
        case .clickAlone, nil:
            return nil
        }
    }

    /// The part `seconds` into the song is in: of those holding it, one
    /// marked in another, as a hard bar is in a chorus or a way in across
    /// where a verse meets it, rather than the other; the later where two
    /// only overlap, as a section saved with a bar before it overlaps the
    /// one before. A part is in another when it is the shorter and half
    /// of it or more lies in the other.
    private func innermost(holding seconds: Double) -> Section? {
        let holding = sections.filter { $0.seconds.contains(seconds) }
        return holding.last { outer in !holding.contains { $0.isMarked(in: outer) } }
    }
}

extension PartsOfSong.Section {
    /// Whether it is a part marked in `other`: the shorter, with half of
    /// it or more in `other`.
    fileprivate func isMarked(in other: Self) -> Bool {
        let length = seconds.upperBound - seconds.lowerBound
        let shared =
            min(seconds.upperBound, other.seconds.upperBound)
            - max(seconds.lowerBound, other.seconds.lowerBound)
        return id != other.id
            && length < other.seconds.upperBound - other.seconds.lowerBound
            && shared >= length / 2
    }
}

extension PartsOfSong {

    /// Each part's misses in `runs`, in the order played, since it last
    /// passed: clean in a row enough times over it, or over the whole
    /// song, in one stretch. A miss in a whole run says no part; a clean
    /// run of a loop inside a part isn't the whole part, so it passes
    /// nothing.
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
                case .part(let id), .inside(let id): misses[id, default: 0] += 1
                case .wholeSong: break
                }
                continue
            }
            switch run.over {
            case .part(let id):
                cleanInARow += 1
                if cleanInARow >= cleanToPass { misses[id] = nil }
            case .wholeSong:
                cleanInARow += 1
                if cleanInARow >= cleanToPass { misses.removeAll() }
            case .inside:
                break
            }
        }
        return misses
    }
}
