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
    /// The fastest clean rep of the song being learned that week (its
    /// step, eyes closed, or a short session's one item on it), nil
    /// without one. A review plays older work, so it isn't counted.
    public let bestSongTempo: Int?
    /// Whether the week's practice days reached the weekly goal.
    public let metGoal: Bool

    /// Week `number` from `start`, as practiced.
    public init(
        number: Int, start: Date, fullDays: Int, shortDays: Int, bestScaleTempo: Int?,
        bestSongTempo: Int?, metGoal: Bool
    ) {
        self.number = number
        self.start = start
        self.fullDays = fullDays
        self.shortDays = shortDays
        self.bestScaleTempo = bestScaleTempo
        self.bestSongTempo = bestSongTempo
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
                bestSongTempo: Self.bestCleanTempo(of: steps.filter(\.playsTheSessionsSong)),
                metGoal: goalDays > 0 && practice.count >= goalDays)
        }
    }

    /// The fastest clean rep at a known tempo in `steps`.
    private static func bestCleanTempo(of steps: [SessionStep]) -> Int? {
        steps.flatMap(\.orderedReps).filter(\.isClean).compactMap(\.tempoBPM).max()
    }
}

extension SessionStep {
    /// Whether the step plays the song its session works on: the song,
    /// eyes closed, or a short session's one item when it has a song.
    fileprivate var playsTheSessionsSong: Bool {
        switch kind {
        case "song", "eyesClosed": true
        case "oneItem": session?.songPath != nil
        default: false
        }
    }
}
