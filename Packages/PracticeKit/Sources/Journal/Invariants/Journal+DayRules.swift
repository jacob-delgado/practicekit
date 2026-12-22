import Foundation
import PracticeVocabulary
import SwiftData

/// The rules of the days rows count for: each the day its row began, in
/// a time zone somewhere.
extension Journal {
    static var dayRules: [InvariantRule] {
        [
            dayItBegan(\PracticeSession.person, \.startedAt, \.dayValue),
            dayItBegan(\PlayTime.person, \.startedAt, \.dayValue),
        ]
    }

    /// The westmost time zone's distance from GMT, UTC-12.
    private static let westmostSecondsFromGMT = -12 * 3_600.0
    /// The eastmost time zone's distance from GMT, UTC+14.
    private static let eastmostSecondsFromGMT = 14 * 3_600.0

    /// The latest day a row begun at `start` can count for: its start's
    /// day in the eastmost time zone. A read newest first by start stops
    /// once it is before the day it wants.
    static func latestDay(ofRowBegunAt start: Date) -> DayNumber {
        var gmt = Calendar(identifier: .gregorian)
        gmt.timeZone = .gmt
        return DayNumber(start + eastmostSecondsFromGMT, in: gmt)
    }

    /// Each row of `Row` counts for a day its start, at `startedAt`, falls
    /// on in some time zone, from UTC-12 to UTC+14, as `day` keeps it. The
    /// rows `person` ties to someone being removed are left out, found by
    /// their link alone, so a row whose person is gone is read, not its
    /// person.
    private static func dayItBegan<Row: PersistentModel>(
        _ person: KeyPath<Row, Person> & Sendable, _ startedAt: KeyPath<Row, Date>,
        _ day: KeyPath<Row, Int>
    ) -> InvariantRule {
        let name = "day \(String(describing: Row.self)).dayValue"
        return InvariantRule(name: name, walksRows: true) { context in
            let removed = try context.fetch(FetchDescriptor<RemovedPerson>()).map(\.id)
            let beingRemoved = try context.fetchIdentifiers(
                FetchDescriptor<Person>(predicate: #Predicate { removed.contains($0.id) }))
            let rows = try context.fetch(
                FetchDescriptor(
                    predicate: LinkPredicate.rows(whose: person, isNotAmong: beingRemoved)))
            var gmt = Calendar(identifier: .gregorian)
            gmt.timeZone = .gmt
            return rows.count { row in
                let start = row[keyPath: startedAt]
                let westmost = DayNumber(start + westmostSecondsFromGMT, in: gmt)
                let eastmost = DayNumber(start + eastmostSecondsFromGMT, in: gmt)
                return !(westmost.rawValue...eastmost.rawValue).contains(row[keyPath: day])
            }
        }
    }
}
