import Foundation
import Journal
import Practice
import SwiftData

/// Are you getting better? (docs/design.md, *Progress*): the last 7 days
/// against the 30 before them, measure by measure.
extension ProgressModel {
    /// The last 7 days against the 30 before them, whatever the range shown.
    func measuresOfGettingBetter(for person: Person, now: Date) throws -> [Measure] {
        guard let journal,
            let weekAgo = calendar.date(byAdding: .day, value: -7, to: now),
            let monthBefore = calendar.date(byAdding: .day, value: -37, to: now)
        else { return [] }
        let recent = try journal.sessions(for: person, in: DateInterval(start: weekAgo, end: now))
        let before = try journal.sessions(
            for: person, in: DateInterval(start: monthBefore, end: weekAgo))
        func clean(_ sessions: [PracticeSession]) -> [Double] {
            sessions.compactMap { session in
                let reps = Self.reps(in: session).filter { !$0.isColdRun }
                return reps.isEmpty
                    ? nil : Double(reps.filter(\.isClean).count) / Double(reps.count)
            }
        }
        func coldRuns(_ sessions: [PracticeSession]) -> [Double] {
            sessions.compactMap { session in
                Self.reps(in: session).first(where: \.isColdRun).map { $0.isClean ? 1 : 0 }
            }
        }
        let drills = try journal.container.mainContext.fetch(FetchDescriptor<ChangeDrill>())
        let mine = drills.filter { $0.personID == person.id }
        let changesRecent = mine.filter { $0.at >= weekAgo }.map { Double($0.count) }
        let changesBefore = mine.filter { $0.at >= monthBefore && $0.at < weekAgo }.map {
            Double($0.count)
        }
        return [
            Measure(
                name: "Clean reps", trend: .compare(recent: clean(recent), before: clean(before)),
                evidence:
                    "Share of reps played clean, from \(clean(recent).count) recent and \(clean(before).count) earlier sessions."
            ),
            Measure(
                name: "Cold runs clean",
                trend: .compare(recent: coldRuns(recent), before: coldRuns(before)),
                evidence:
                    "First tries before warming up, from \(coldRuns(recent).count) recent and \(coldRuns(before).count) earlier sessions."
            ),
            Measure(
                name: "Chord changes per minute",
                trend: .compare(recent: changesRecent, before: changesBefore),
                evidence:
                    "One-minute drills, \(changesRecent.count) recent and \(changesBefore.count) earlier."
            ),
        ]
    }
}
