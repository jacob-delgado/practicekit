import Foundation

/// One week of a practice block, for the Journal's 12-week view
/// (docs/design.md, *Journal*).
public struct BlockWeek: Equatable, Sendable {
    /// The week in its block, from 1.
    public let number: Int
    /// Its first day.
    public let start: Date
    /// Days with ten minutes or more, and days with less.
    public let fullDays: Int, shortDays: Int
    /// The fastest clean scale rep at a known tempo that week, nil without
    /// one.
    public let bestScaleTempo: Int?
    /// The fastest clean warm rep of each song learned that week, by song
    /// path: from its step, eyes closed, or a short session's one item on
    /// it, cold runs aside. A review plays older work, so it isn't
    /// counted. Tempos of different songs don't compare; see
    /// ``songClosestToFullSpeed(fullSpeeds:)``.
    public let bestSongTempos: [String: Int]
    /// Whether the week's practice days reached the weekly goal.
    public let metGoal: Bool

    /// Week `number` from `start`, as practiced.
    public init(
        number: Int, start: Date, fullDays: Int, shortDays: Int, bestScaleTempo: Int?,
        bestSongTempos: [String: Int], metGoal: Bool
    ) {
        self.number = number
        self.start = start
        self.fullDays = fullDays
        self.shortDays = shortDays
        self.bestScaleTempo = bestScaleTempo
        self.bestSongTempos = bestSongTempos
        self.metGoal = metGoal
    }
}

extension Journal {
    /// Every week of the block `date` falls in, from its first, weeks
    /// counted from the person's first session like ``blockPosition``.
    /// Empty before they first practiced. A week met the goal when it had
    /// `goalDays` practice days, short ones included.
    public func blockWeeks(
        for person: Person, at date: Date, blockWeeks: Int, goalDays: Int,
        calendar: Calendar = .current
    ) throws -> [BlockWeek] {
        guard
            let position = try blockPosition(
                for: person, at: date, blockWeeks: blockWeeks, calendar: calendar),
            let first = try sessions(
                for: person, in: DateInterval(start: .distantPast, end: .distantFuture)
            ).first,
            let blockStart = calendar.date(
                byAdding: .day, value: (position.block - 1) * blockWeeks * 7,
                to: calendar.startOfDay(for: first.startedAt))
        else { return [] }
        return try (0..<blockWeeks).compactMap { index in
            guard let start = calendar.date(byAdding: .day, value: index * 7, to: blockStart),
                let end = calendar.date(byAdding: .day, value: 7, to: start)
            else { return nil }
            let week = DateInterval(start: start, end: end)
            let practice = try practiceDays(for: person, in: week, calendar: calendar)
            let full = practice.values.filter { $0 == .full }.count
            let steps = try days(for: person, in: week, calendar: calendar)
                .flatMap(\.sessions).flatMap(\.orderedSteps)
            return BlockWeek(
                number: index + 1, start: start, fullDays: full, shortDays: practice.count - full,
                bestScaleTempo: Self.bestCleanTempo(of: steps.filter { $0.kind == "scale" }),
                bestSongTempos: Self.bestCleanTempos(of: steps.filter(\.playsTheSessionsSong)),
                metGoal: goalDays > 0 && practice.count >= goalDays)
        }
    }

    /// The fastest clean rep at a known tempo in `steps`.
    private static func bestCleanTempo(of steps: [SessionStep]) -> Int? {
        steps.flatMap(\.orderedReps).filter(\.isClean).compactMap(\.tempoBPM).max()
    }

    /// The fastest clean warm rep at a known tempo in `steps`, by the path
    /// of the song each step's session works on.
    private static func bestCleanTempos(of steps: [SessionStep]) -> [String: Int] {
        var best: [String: Int] = [:]
        for step in steps {
            guard let song = step.session?.songPath else { continue }
            for rep in step.orderedReps where rep.isClean && !rep.isColdRun {
                guard let bpm = rep.tempoBPM else { continue }
                best[song] = max(best[song] ?? bpm, bpm)
            }
        }
        return best
    }
}

extension BlockWeek {
    /// The song the week came closest to playing at full speed, given each
    /// song's full speed in BPM by path: a fair figure across songs, where
    /// the fastest tempo would favor a fast song. Nil when the week played
    /// no song whose full speed is known.
    public func songClosestToFullSpeed(fullSpeeds: [String: Int]) -> SongTempo? {
        bestSongTempos.compactMap { path, bpm in
            fullSpeeds[path].flatMap {
                $0 > 0 ? SongTempo(path: path, bpm: bpm, fullSpeedBPM: $0) : nil
            }
        }
        // By path on a tie, so the same week always names the same song.
        .max { ($0.share, $1.path) < ($1.share, $0.path) }
    }
}

/// A song's best clean tempo against its full speed.
public struct SongTempo: Equatable, Sendable {
    /// The song's path in the library.
    public let path: String
    /// Its best clean tempo, in BPM.
    public let bpm: Int
    /// Its tempo at full speed, in BPM.
    public let fullSpeedBPM: Int

    /// The song at `path`, played at `bpm` of `fullSpeedBPM`.
    public init(path: String, bpm: Int, fullSpeedBPM: Int) {
        self.path = path
        self.bpm = bpm
        self.fullSpeedBPM = fullSpeedBPM
    }

    /// The tempo as a share of full speed: 0.5 at half speed.
    public var share: Double { Double(bpm) / Double(fullSpeedBPM) }
}
