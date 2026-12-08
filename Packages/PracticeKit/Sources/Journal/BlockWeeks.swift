import Foundation

/// A song's week: its clean warm runs, and the fastest at a known tempo.
public struct SongWeek: Equatable, Sendable {
    /// Its clean warm runs.
    public let cleanRuns: Int
    /// The fastest of them at a known tempo, in BPM; nil when none had one.
    public let bestBPM: Int?

    /// `cleanRuns` clean warm runs, the fastest at `bestBPM`.
    public init(cleanRuns: Int, bestBPM: Int?) {
        self.cleanRuns = cleanRuns
        self.bestBPM = bestBPM
    }
}

/// One week of a practice block, for the Journal's 12-week view
/// (docs/design.md, *Journal*).
public struct BlockWeek: Equatable, Sendable {
    /// The week in its block, from 1.
    public let number: Int
    /// Its first day.
    public let start: Date
    /// Days with ten minutes or more, and days with less.
    public let fullDays: Int, shortDays: Int
    /// Whether a session that week had a scale step: the week's scale
    /// figure is the gate's parts passed, read from the scale path.
    public let practicedScales: Bool
    /// Each song learned that week, by path: its clean warm runs, from its
    /// step, eyes closed, or a short session's one item on it, cold runs
    /// aside. A review plays older work, so it isn't counted. See
    /// ``mostPracticedSong(fullSpeeds:)``.
    public let songs: [String: SongWeek]
    /// Whether the week's practice days reached the weekly goal.
    public let metGoal: Bool

    /// Week `number` from `start`, as practiced.
    public init(
        number: Int, start: Date, fullDays: Int, shortDays: Int, practicedScales: Bool,
        songs: [String: SongWeek], metGoal: Bool
    ) {
        self.number = number
        self.start = start
        self.fullDays = fullDays
        self.shortDays = shortDays
        self.practicedScales = practicedScales
        self.songs = songs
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
                // Planned isn't practiced: a step reached, or with reps.
                practicedScales: steps.contains {
                    $0.kind == "scale" && ($0.startedAt != nil || !$0.orderedReps.isEmpty)
                },
                songs: Self.songs(in: steps.filter(\.playsTheSessionsSong)),
                metGoal: goalDays > 0 && practice.count >= goalDays)
        }
    }

    /// The clean warm reps in `steps`, by the path of the song each
    /// step's session works on.
    private static func songs(in steps: [SessionStep]) -> [String: SongWeek] {
        var runs: [String: [RepRecord]] = [:]
        for step in steps {
            guard let song = step.session?.songPath else { continue }
            runs[song, default: []] += step.orderedReps.filter { $0.isClean && !$0.isColdRun }
        }
        return runs.filter { !$0.value.isEmpty }.mapValues {
            SongWeek(cleanRuns: $0.count, bestBPM: $0.compactMap(\.tempoBPM).max())
        }
    }
}

extension BlockWeek {
    /// The song worked on most that week, by clean runs, with its best
    /// tempo against its full speed, given each song's full speed in BPM
    /// by path: what the week did for the song being learned, which an
    /// older song played faster would hide. Nil when its full speed or
    /// tempo isn't known, rather than another song's figure.
    public func mostPracticedSong(fullSpeeds: [String: Int]) -> SongTempo? {
        // By path on a tie, so the same week always names the same song.
        guard
            let (path, week) = songs.max(by: {
                ($0.value.cleanRuns, $1.key) < ($1.value.cleanRuns, $0.key)
            }),
            let bpm = week.bestBPM, let fullSpeed = fullSpeeds[path], fullSpeed > 0
        else { return nil }
        return SongTempo(path: path, bpm: bpm, fullSpeedBPM: fullSpeed)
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
