import Foundation
import Journal
import Observation
import Practice

/// The journal screen: a month of practice and the days in it.
@MainActor
@Observable
final class JournalModel {
    private(set) var month: Date
    private(set) var days: [JournalDay] = []
    private(set) var block: BlockPosition?
    var expanded: Set<Date> = []
    let rules = PracticeRules()
    private let journal: Journal?
    private let calendar = Calendar.current

    init(journal: Journal?, now: Date = .now) {
        self.journal = journal
        month = Calendar.current.dateInterval(of: .month, for: now)?.start ?? now
    }

    /// The month's days in calendar rows, with nil padding before the first.
    var grid: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let leading = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        let dates = range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: leading) + dates
    }

    var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    func day(_ date: Date) -> JournalDay? {
        days.first { calendar.isDate($0.day, inSameDayAs: date) }
    }

    func refresh(for person: Person?, now: Date = .now) {
        guard let journal, let person, let interval = calendar.dateInterval(of: .month, for: month)
        else {
            days = []
            return
        }
        days = (try? journal.days(for: person, in: interval)) ?? []
        block = try? journal.blockPosition(for: person, at: now, blockWeeks: rules.blockWeeks)
    }

    func showMonth(_ offset: Int, for person: Person?) {
        month = calendar.date(byAdding: .month, value: offset, to: month) ?? month
        refresh(for: person)
    }

    func expandAll() { expanded = Set(days.map(\.day)) }
    func collapseAll() { expanded = [] }
}
