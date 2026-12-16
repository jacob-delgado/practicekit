import Foundation
import Journal
import Practice
import PracticeVocabulary

/// What we noticed, from the sessions' reps, the lesson days and the
/// slow-downs taken.
extension ProgressModel {
    /// Late nights, breaks, lessons and slowing down, when there is enough
    /// to say.
    func noticed(
        sessions: [PracticeSession], lessonDays: [Date], for person: Person,
        in interval: DateInterval
    ) throws -> [String] {
        let slowDowns = try journal.helpTaken(for: person, in: interval)
            .filter(\.suggestion.isSlowingDown).map(\.at)
        let reps = sessions.flatMap(Self.reps).map {
            Noticed.Rep(at: $0.playedAt, isClean: $0.isClean, isColdRun: $0.isColdRun)
        }
        return [
            Noticed.lateNights(reps, calendar: calendar),
            Noticed.breaks(reps, calendar: calendar),
            Noticed.lessons(reps, lessonDays: lessonDays, calendar: calendar),
            Noticed.slowingDown(reps, slowDowns: slowDowns),
        ].compactMap { $0 }
    }

    /// Plain findings from the `paced` steps, their `paces` and the
    /// `bestTimes` of the week, each with its evidence; none where the
    /// data is thin.
    static func noticed(
        paced: [SessionStep], paces: [StepPace: Int], bestTimes: [BestSlot], calendar: Calendar
    ) -> [String] {
        var found: [String] = []
        let total = paces.values.reduce(0, +)
        if total >= 10, let over = paces[.over], over > 0 {
            let byKind = Dictionary(
                grouping: paced.filter { step in
                    step.actualSeconds.map {
                        StepPace.of(planned: step.plannedSeconds, actual: $0) == .over
                    } ?? false
                },
                by: \.kind)
            let most = byKind.max { $0.value.count < $1.value.count }?.key
            let name = most?.title.lowercased()
            found.append(
                "\(over) of \(total) steps ran over their time\(name.map { ", most often \($0)" } ?? "")."
            )
        }
        if let best = bestTimes.filter({ _ in bestTimes.count >= BestTimes.slotsToChart }).max(by: {
            $0.share < $1.share
        }) {
            let weekday = calendar.weekdaySymbols[best.weekday - 1]
            found.append(
                "Your cleanest reps come on \(weekday) \(Self.name(best.part)): \(Int((best.share * 100).rounded()))% clean."
            )
        }
        return found
    }
}
