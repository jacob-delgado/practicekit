import Foundation
import Journal
import Practice
import PracticeVocabulary

/// What we noticed, from the reps, the lesson days and the
/// slow-downs taken.
extension ProgressModel {
    /// Late nights, breaks, lessons and slowing down, from the `reps` in
    /// `interval`, when there is enough to say.
    func noticed(
        reps: [Noticed.Rep], lessonDays: [DayNumber], for person: Person,
        in interval: DateInterval
    ) throws -> [String] {
        let slowDowns = try journal.helpTaken(for: person, in: interval)
            .filter(\.suggestion.isSlowingDown).map(\.at)
        return [
            Noticed.lateNights(reps, calendar: calendar),
            Noticed.breaks(reps),
            Noticed.lessons(reps, lessonDays: lessonDays),
            Noticed.slowingDown(reps, slowDowns: slowDowns),
        ].compactMap { $0 }
    }

    /// Plain findings from the `paced` steps and their `paces`, with
    /// their evidence; none where the data is thin. When the person plays
    /// cleanest is its chart's answer, said there alone.
    static func noticed(paced: [PacedStep], paces: [StepPace: Int]) -> [String] {
        var found: [String] = []
        let total = paces.values.reduce(0, +)
        if total >= 10, let over = paces[.over], over > 0 {
            let byKind = Dictionary(
                grouping: paced.filter {
                    StepPace.of(planned: $0.plannedSeconds, actual: $0.actualSeconds) == .over
                },
                by: \.kind)
            let most = byKind.max { $0.value.count < $1.value.count }?.key
            let name = most?.title.lowercased()
            found.append(
                "\(over) of \(total) steps ran over their time\(name.map { ", most often \($0)" } ?? "")."
            )
        }
        return found
    }
}

extension ProgressModel {
    /// Each slot of the week's grid with `reps`, each item's read against
    /// it.
    func bestSlots(of reps: [PracticeItem?: [BestTimes.Rep]]) -> [BestSlot] {
        let grid = BestTimes.grid(reps, calendar: calendar)
        let cleanest = BestTimes.cleanest(in: grid)
        return grid.flatMap { weekday, slots in
            slots.map {
                BestSlot(
                    weekday: weekday, part: $0.key, slot: $0.value,
                    isCleanest: cleanest?.weekday == weekday && cleanest?.part == $0.key)
            }
        }
    }
}
