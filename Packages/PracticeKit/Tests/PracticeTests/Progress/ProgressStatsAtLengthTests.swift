import Foundation
import Practice
import PracticeVocabulary
import Testing

/// What we noticed, the week's best times and the cards right the first
/// time over Progress's All, tens of thousands of reps and answers: the
/// same findings, slots and shares as each rule says them one by one
/// (`RepByRep`, each rule as it was first written), slow-downs and
/// lessons close enough together to share reps, and a change of the
/// clocks, included.
struct ProgressStatsAtLengthTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        return calendar
    }

    /// Monday, December 7, 2026, at midnight in Los Angeles: 120 days
    /// from it cross the clocks' change on March 14, 2027.
    private static let first = Date(timeIntervalSince1970: 1_796_716_800)

    /// The days after the first that a lesson is on.
    private static let lessonsOn: Set = [20, 25, 60, 95]

    /// A seeded history over 120 days.
    private struct History {
        var reps: [Noticed.Rep] = []
        /// Each warm rep and what it was of, in the order played.
        var itemReps: [(item: PracticeItem?, rep: BestTimes.Rep)] = []

        /// The warm reps by item, as the grid takes them.
        var repsByItem: [PracticeItem?: [BestTimes.Rep]] {
            Dictionary(grouping: itemReps, by: \.item).mapValues { $0.map(\.rep) }
        }
        var slowDowns: [Date] = []
        var lessonDays: [DayNumber] = []
        var answers: [GettingBetter.Answer] = []
    }

    /// Sittings on most of 120 days at any hour, each a cold run and up
    /// to 40 reps a minute or less apart; slow-downs in half the
    /// sittings, some two within ten minutes; lessons on four days, two
    /// of them five days apart. Reps are cleaner after a slow-down and in
    /// the week after a lesson, and less clean late at night, so each
    /// finding has something to say.
    private static func history(seed: UInt64) -> History {
        var random = SeededGenerator(seed: seed)
        var history = History()
        let items: [PracticeItem?] = [.section(id: .verse), .scale(id: "A-minorPentatonic-1"), nil]
        var lastLesson = Int.min / 2
        for offset in 0..<120 {
            let day = DayNumber(first + Double(offset) * 86_400 + 43_200, in: calendar)
            if lessonsOn.contains(offset) {
                history.lessonDays.append(day)
                lastLesson = day.rawValue
            }
            guard Int.random(in: 0..<5, using: &random) > 0 else { continue }
            var at = day.start(in: calendar) + Double.random(in: 0..<86_000, using: &random)
            let slowsDown = Bool.random(using: &random)
            let slowedAt = at + Double.random(in: 0..<1_200, using: &random)
            if slowsDown {
                history.slowDowns.append(slowedAt)
                if Bool.random(using: &random) { history.slowDowns.append(slowedAt + 300) }
            }
            let afterALesson = (1..<8).contains(day.rawValue - lastLesson)
            for index in 0...Int.random(in: 1...40, using: &random) {
                let chance = chanceOfClean(
                    slowedDown: slowsDown && at >= slowedAt, afterALesson: afterALesson,
                    lateAtNight: BestTimes.PartOfDay.of(hour: calendar.component(.hour, from: at))
                        == .lateNight)
                let isClean = Double.random(in: 0..<1, using: &random) < chance
                let item = items[Int.random(in: items.indices, using: &random)]
                history.reps.append(
                    Noticed.Rep(at: at, day: day, isClean: isClean, isColdRun: index == 0))
                if index > 0 {
                    history.itemReps.append((item, BestTimes.Rep(at: at, isClean: isClean)))
                }
                at += Double.random(in: 5...60, using: &random)
            }
            for _ in 0..<Int.random(in: 0...30, using: &random) {
                history.answers.append(
                    GettingBetter.Answer(
                        cardID: "card \(Int.random(in: 0..<12, using: &random))", at: at,
                        wasRight: Bool.random(using: &random)))
                at += Double.random(in: 1...90, using: &random)
            }
        }
        // The app's reps come session by session, not always in the
        // order played.
        if seed.isMultiple(of: 2) { history.reps.shuffle(using: &random) }
        return history
    }

    private static func chanceOfClean(
        slowedDown: Bool, afterALesson: Bool, lateAtNight: Bool
    ) -> Double {
        [slowedDown ? 0.25 : 0, afterALesson ? 0.35 : 0, lateAtNight ? -0.25 : 0]
            .reduce(0.5, +)
    }

    @Test(arguments: 0..<UInt64(12))
    func eachFindingIsWhatItsRuleSaysRepByRep(seed: UInt64) {
        // Arrange
        let history = Self.history(seed: seed)

        // Act
        let found = [
            Noticed.lateNights(history.reps, calendar: Self.calendar),
            Noticed.breaks(history.reps),
            Noticed.lessons(history.reps, lessonDays: history.lessonDays),
            Noticed.slowingDown(history.reps, slowDowns: history.slowDowns),
        ]

        // Assert: the same, and late nights, lessons and slowing down
        // each say something
        let expected = [
            RepByRep.lateNights(history.reps, calendar: Self.calendar),
            RepByRep.breaks(history.reps),
            RepByRep.lessons(history.reps, lessonDays: history.lessonDays),
            RepByRep.slowingDown(history.reps, slowDowns: history.slowDowns),
        ]
        #expect(found == expected)
        #expect(expected[0] != nil, "late nights")
        #expect(expected[2] != nil, "lessons")
        #expect(expected[3] != nil, "slowing down")
    }

    @Test(arguments: 0..<UInt64(12))
    func eachSlotIsWhatTheGridSaysRepByRep(seed: UInt64) {
        // Arrange
        let history = Self.history(seed: seed)

        // Act
        let grid = BestTimes.grid(history.repsByItem, calendar: Self.calendar)

        // Assert
        let expected = RepByRep.grid(history.itemReps, calendar: Self.calendar)
        #expect(
            grid.mapValues { $0.mapValues(\.reps) } == expected.mapValues { $0.mapValues(\.reps) })
        for (weekday, parts) in expected {
            for (part, slot) in parts {
                #expect(grid[weekday]?[part]?.cleanReps == slot.cleanReps)
                #expect(abs((grid[weekday]?[part]?.difference ?? -2) - slot.difference) < 1e-9)
            }
        }
    }
}

extension ProgressStatsAtLengthTests {
    /// Pyongyang put its clocks on half an hour at 11:30 PM on Friday,
    /// May 4, 2018: from then its reps are Saturday's, past midnight.
    @Test func aChangeOfTheClocksOffTheHourStartsItsHourThere() {
        // Arrange: a rep every 97 seconds from 9 PM to 2 AM, there
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Pyongyang") ?? .gmt
        let ninePM = Date(timeIntervalSince1970: 1_525_437_000)
        let reps: [(item: PracticeItem?, rep: BestTimes.Rep)] = (0..<167).map { index in
            (nil, BestTimes.Rep(at: ninePM + Double(index) * 97, isClean: index % 3 != 0))
        }

        // Act
        let grid = BestTimes.grid([nil: reps.map(\.rep)], calendar: calendar)

        // Assert
        let expected = RepByRep.grid(reps, calendar: calendar)
        #expect(
            grid.mapValues { $0.mapValues(\.reps) } == expected.mapValues { $0.mapValues(\.reps) })
        #expect(grid[7]?[.lateNight] != nil)
    }

    /// A rep on the hour is that hour's, though one a second before it
    /// was the hour before's.
    @Test func aRepOnTheHourIsTheHoursItBegins() {
        // Arrange: on each of ten days, a rep a second before 10 PM and
        // one at 10 PM
        let reps = (0..<10).flatMap { offset in
            let tenPM =
                DayNumber(Self.first + Double(offset) * 86_400 + 43_200, in: Self.calendar)
                .start(in: Self.calendar) + 22 * 3_600
            return [
                BestTimes.Rep(at: tenPM - 1, isClean: true),
                BestTimes.Rep(at: tenPM, isClean: false),
            ]
        }

        // Act
        let grid = BestTimes.grid([nil: reps], calendar: Self.calendar)

        // Assert: ten in the evening, ten late at night
        let repsIn = { (part: BestTimes.PartOfDay) in
            grid.values.compactMap { $0[part]?.reps }.reduce(0, +)
        }
        #expect(repsIn(.evening) == 10)
        #expect(repsIn(.lateNight) == 10)
    }

    @Test(arguments: 0..<UInt64(12))
    func eachDaysShareRightTheFirstTimeIsWhatItSaysAnswerByAnswer(seed: UInt64) {
        // Arrange
        let history = Self.history(seed: seed)

        // Act
        let shares = GettingBetter.rightFirstTime(history.answers, calendar: Self.calendar)

        // Assert
        #expect(shares == RepByRep.rightFirstTime(history.answers, calendar: Self.calendar))
        #expect(shares.count > 60)
    }
}

/// Each rule as it was first written, rep by rep: every slow-down and
/// lesson filtered every rep, and every rep and answer read the
/// calendar or hashed its item, which over a decade's All took the main
/// actor three seconds.
private enum RepByRep {
    static func lateNights(_ reps: [Noticed.Rep], calendar: Calendar) -> String? {
        let warm = reps.filter { !$0.isColdRun }
        let late = warm.filter {
            BestTimes.PartOfDay.of(hour: calendar.component(.hour, from: $0.at)) == .lateNight
        }
        let rest = warm.filter {
            BestTimes.PartOfDay.of(hour: calendar.component(.hour, from: $0.at)) != .lateNight
        }
        guard let (lateShare, restShare) = compare(late, rest, floor: Noticed.repFloor) else {
            return nil
        }
        return
            "Late at night, \(lateShare)% of your reps are clean, against \(restShare)% the rest of the day (from \(late.count) late reps and \(rest.count) others)."
    }

    static func breaks(_ reps: [Noticed.Rep]) -> String? {
        let days = Set(reps.map(\.day)).sorted()
        var daysSince: [DayNumber: Int] = [:]
        for (earlier, day) in zip(days, days.dropFirst()) {
            daysSince[day] = day.rawValue - earlier.rawValue
        }
        let cold = reps.filter(\.isColdRun)
        let apart = cold.filter { (daysSince[$0.day] ?? 0) >= 3 }
        let close = cold.filter { (1...2).contains(daysSince[$0.day] ?? 0) }
        guard let (apartShare, closeShare) = compare(apart, close, floor: Noticed.coldRunFloor)
        else { return nil }
        return
            "After two or more days off, \(apartShare)% of your cold runs are clean, against \(closeShare)% after a day or less (from \(apart.count) and \(close.count) cold runs)."
    }

    static func rightFirstTime(_ answers: [GettingBetter.Answer], calendar: Calendar) -> [Double] {
        let byDay = Dictionary(grouping: answers) { calendar.startOfDay(for: $0.at) }
        return byDay.keys.sorted().compactMap { day in
            var seen = Set<String>()
            let firsts = (byDay[day] ?? []).sorted { $0.at < $1.at }.filter {
                seen.insert($0.cardID).inserted
            }
            guard !firsts.isEmpty else { return nil }
            return Double(firsts.filter(\.wasRight).count) / Double(firsts.count)
        }
    }

    static func lessons(_ reps: [Noticed.Rep], lessonDays: [DayNumber]) -> String? {
        let warm = reps.filter { !$0.isColdRun }
        var before: [Noticed.Rep] = []
        var after: [Noticed.Rep] = []
        for lesson in lessonDays.map(\.rawValue) {
            before += warm.filter { (lesson - 7..<lesson).contains($0.day.rawValue) }
            after += warm.filter { (lesson + 1..<lesson + 8).contains($0.day.rawValue) }
        }
        guard let (afterShare, beforeShare) = compare(after, before, floor: Noticed.repFloor)
        else { return nil }
        return
            "In the week after a lesson, \(afterShare)% of your reps are clean, against \(beforeShare)% in the week before (from \(after.count) and \(before.count) reps)."
    }

    static func slowingDown(_ reps: [Noticed.Rep], slowDowns: [Date]) -> String? {
        let warm = reps.filter { !$0.isColdRun }
        let window = Noticed.slowDownWindow
        var before: [Noticed.Rep] = []
        var after: [Noticed.Rep] = []
        for slowed in slowDowns {
            before += warm.filter { $0.at >= slowed - window && $0.at < slowed }
            after += warm.filter { $0.at >= slowed && $0.at < slowed + window }
        }
        guard let (afterShare, beforeShare) = compare(after, before, floor: Noticed.repFloor)
        else { return nil }
        return
            "After slowing down, \(afterShare)% of your reps were clean, against \(beforeShare)% in the minutes before (from \(after.count) and \(before.count) reps)."
    }

    private static func compare(
        _ first: [Noticed.Rep], _ second: [Noticed.Rep], floor: Int
    ) -> (Int, Int)? {
        guard first.count >= floor, second.count >= floor else { return nil }
        let share = { (reps: [Noticed.Rep]) in
            Int((Double(reps.filter(\.isClean).count) / Double(reps.count) * 100).rounded())
        }
        let (one, two) = (share(first), share(second))
        return abs(one - two) >= Noticed.gap ? (one, two) : nil
    }

    static func grid(
        _ itemReps: [(item: PracticeItem?, rep: BestTimes.Rep)], calendar: Calendar
    ) -> [Int: [BestTimes.PartOfDay: BestTimes.Slot]] {
        guard !itemReps.isEmpty else { return [:] }
        let share = { (reps: [BestTimes.Rep]) in
            Double(reps.filter(\.isClean).count) / Double(reps.count)
        }
        let usual = Dictionary(grouping: itemReps, by: \.item).mapValues { share($0.map(\.rep)) }
        var slots: [Int: [BestTimes.PartOfDay: [(isClean: Bool, difference: Double)]]] = [:]
        for (item, rep) in itemReps {
            let weekday = calendar.component(.weekday, from: rep.at)
            let part = BestTimes.PartOfDay.of(hour: calendar.component(.hour, from: rep.at))
            slots[weekday, default: [:]][part, default: []].append(
                (rep.isClean, (rep.isClean ? 1 : 0) - (usual[item] ?? 0)))
        }
        return slots.mapValues { parts in
            parts.mapValues { reps in
                BestTimes.Slot(
                    reps: reps.count, cleanReps: reps.count(where: \.isClean),
                    difference: reps.map(\.difference).reduce(0, +) / Double(reps.count))
            }
        }
    }
}

/// A generator that gives the same numbers for the same seed
/// (SplitMix64), so a seeded history is the same each run.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
