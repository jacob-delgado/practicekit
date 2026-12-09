import Foundation

/// A week of a person's practice as Today shows it: what each day was or
/// will be, and how many were practiced.
public struct PracticeWeek: Equatable, Sendable {
    /// What a day of the week was or will be.
    public enum Mark: CaseIterable, Equatable, Sendable {
        /// Practiced ``JournalDay/fullDayMinutes`` or more.
        case full
        /// Practiced, for less.
        case short
        /// Past and not practiced, after the first day practiced.
        case rest
        /// Today, not practiced yet, or a day still to come.
        case ahead
        /// Before the first day the person practiced: not a missed day.
        case beforeStart
    }

    /// The week's days, each at its start.
    public let days: [Date]
    private let practice: [Date: JournalDay.Kind]
    private let firstPracticeDay: Date?
    private let today: Date

    /// The week of `days` (each at its start), its days practiced and how,
    /// the first day the person ever practiced, and the start of today.
    public init(
        days: [Date], practice: [Date: JournalDay.Kind], firstPracticeDay: Date?, today: Date
    ) {
        self.days = days
        self.practice = practice
        self.firstPracticeDay = firstPracticeDay
        self.today = today
    }

    /// A week with no days yet, before the journal is read.
    public static let empty = PracticeWeek(
        days: [], practice: [:], firstPracticeDay: nil, today: .distantPast)

    /// How many of its days were practiced.
    public var practicedDays: Int { practice.count }

    /// What `day` was or will be. A past day not practiced is a rest day
    /// once the person has practiced; before that it is no day missed.
    public func mark(of day: Date) -> Mark {
        switch practice[day] {
        case .full: return .full
        case .short: return .short
        case nil:
            guard day < today else { return .ahead }
            return firstPracticeDay.map { day > $0 } == true ? .rest : .beforeStart
        }
    }
}
