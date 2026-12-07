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
    /// The fastest clean rep at a known tempo that week, nil without one.
    public let bestTempo: Int?
    /// Whether the week's practice days reached the weekly goal.
    public let metGoal: Bool

    /// Week `number` from `start`, as practiced.
    public init(
        number: Int, start: Date, fullDays: Int, shortDays: Int, bestTempo: Int?, metGoal: Bool
    ) {
        self.number = number
        self.start = start
        self.fullDays = fullDays
        self.shortDays = shortDays
        self.bestTempo = bestTempo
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
            let tempos = try days(for: person, in: week, calendar: calendar)
                .flatMap(\.sessions).flatMap(\.orderedSteps).flatMap(\.orderedReps)
                .filter(\.isClean).compactMap(\.tempoBPM)
            return BlockWeek(
                number: index + 1, start: start, fullDays: full, shortDays: practice.count - full,
                bestTempo: tempos.max(), metGoal: goalDays > 0 && practice.count >= goalDays)
        }
    }
}
