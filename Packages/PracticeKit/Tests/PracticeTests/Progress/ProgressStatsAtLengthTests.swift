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
                #expect(grid[weekday]?[part]?.days == slot.days)
                #expect(abs((grid[weekday]?[part]?.difference ?? -2) - slot.difference) < 1e-9)
                #expect(abs((grid[weekday]?[part]?.chanceSpread ?? -2) - slot.chanceSpread) < 1e-9)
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

    /// Clocks a quarter or a half hour off the hour, and Lord Howe's,
    /// which go back half an hour at 2 AM on April 5, 2026: each rep is in
    /// the hour its own clock says.
    @Test(arguments: ["Asia/Kathmandu", "Asia/Kolkata", "Australia/Lord_Howe"])
    func eachRepIsInItsClocksHour(zone: String) throws {
        // Arrange: a rep every 97 seconds for two days from April 4, 2026
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let start = Date(timeIntervalSince1970: 1_775_260_800)
        let reps: [(item: PracticeItem?, rep: BestTimes.Rep)] = (0..<1_781).map { index in
            (nil, BestTimes.Rep(at: start + Double(index) * 97, isClean: index % 3 != 0))
        }

        // Act
        let grid = BestTimes.grid([nil: reps.map(\.rep)], calendar: calendar)

        // Assert
        let expected = RepByRep.grid(reps, calendar: calendar)
        #expect(
            grid.mapValues { $0.mapValues(\.reps) } == expected.mapValues { $0.mapValues(\.reps) })
        #expect(
            grid.mapValues { $0.mapValues(\.days) } == expected.mapValues { $0.mapValues(\.days) })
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
        var slots: [Int: [BestTimes.PartOfDay: [Counted]]] = [:]
        for (item, rep) in itemReps {
            let weekday = calendar.component(.weekday, from: rep.at)
            let part = BestTimes.PartOfDay.of(hour: calendar.component(.hour, from: rep.at))
            slots[weekday, default: [:]][part, default: []].append(
                Counted(
                    isClean: rep.isClean, usual: usual[item] ?? 0,
                    day: DayNumber(rep.at, in: calendar)))
        }
        return slots.mapValues { parts in
            parts.mapValues { reps in
                let count = Double(reps.count)
                return BestTimes.Slot(
                    reps: reps.count, cleanReps: reps.count(where: \.isClean),
                    difference: reps.map { ($0.isClean ? 1 : 0) - $0.usual }.reduce(0, +) / count,
                    days: Set(reps.map(\.day)).count,
                    chanceSpread: reps.map { $0.usual * (1 - $0.usual) }.reduce(0, +)
                        .squareRoot() / count)
            }
        }
    }

    /// A rep as a slot counts it: clean or not, its item's usual share
    /// clean, and its day.
    private struct Counted {
        let isClean: Bool
        let usual: Double
        let day: DayNumber
    }
}

struct BestTimesTests {
    /// Thursday, January 1, 1970, at 9 AM and 8 PM in UTC.
    private static let (morning, evening) = (
        Date(timeIntervalSince1970: 9 * 3_600), Date(timeIntervalSince1970: 20 * 3_600)
    )
    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    @Test func eachSlotSaysItsRepsAndHowMuchCleanerThanUsualTheyWent() throws {
        // Arrange
        let calendar = Self.utc
        let (morning, evening) = (Self.morning, Self.evening)
        let reps: [PracticeItem?: [BestTimes.Rep]] = [
            nil: [
                BestTimes.Rep(at: morning, isClean: true),
                BestTimes.Rep(at: morning, isClean: false),
                BestTimes.Rep(at: evening, isClean: true),
            ]
        ]

        // Act
        let grid = BestTimes.grid(reps, calendar: calendar)

        // Assert: usually 2 of 3 clean; the morning 1 of 2, a sixth
        // less clean than usual, and the evening 1 of 1, a third cleaner
        let thursday = try #require(grid[5])
        #expect(thursday[.morning]?.cleanReps == 1)
        #expect(thursday[.morning]?.reps == 2)
        #expect(abs((thursday[.morning]?.difference ?? 0) + 1.0 / 6) < 1e-12)
        #expect(thursday[.evening]?.cleanReps == 1)
        #expect(abs((thursday[.evening]?.difference ?? 0) - 1.0 / 3) < 1e-12)
        #expect(thursday[.afternoon] == nil)
        #expect(grid[1] == nil)
    }

    /// Four reps of a hard song, usually clean 1 time in 10, one of them
    /// clean: 1 of 4 clean, which is 15 points cleaner than usual for it,
    /// never "85% clean".
    @Test func aSlotOfAHardPieceSaysWhatWasPlayedAndHowThatCompares() throws {
        // Arrange: the song's other six reps missed, in the evening
        let song = PracticeItem.song(SongID())
        let reps =
            [true, false, false, false].map { BestTimes.Rep(at: Self.morning, isClean: $0) }
            + Array(repeating: BestTimes.Rep(at: Self.evening, isClean: false), count: 6)

        // Act
        let grid = BestTimes.grid([song: reps], calendar: Self.utc)

        // Assert
        let morning = try #require(grid[5]?[.morning])
        #expect(morning.cleanReps == 1)
        #expect(morning.reps == 4)
        #expect((morning.difference * 100).rounded() == 15)
    }

    /// The sums go item by item in one order, so a figure at an exact
    /// half rounds alike every launch: a dictionary's order changes from
    /// one to the next, and the last bits of a sum with it.
    @Test func aSlotsFiguresComeOutAlikeWhateverTheItemsOrder() throws {
        // Arrange: a scale 1 of 3 clean, its two misses in the morning;
        // a change 1 of 9 clean, 1 of 6 in the morning
        let scale = PracticeItem.scale(id: "A-minorPentatonic-1")
        let change = PracticeItem.change(id: "G-C")
        let scaleReps =
            Array(repeating: BestTimes.Rep(at: Self.morning, isClean: false), count: 2)
            + [BestTimes.Rep(at: Self.evening, isClean: true)]
        let changeReps =
            [true, false, false, false, false, false].map {
                BestTimes.Rep(at: Self.morning, isClean: $0)
            }
            + Array(repeating: BestTimes.Rep(at: Self.evening, isClean: false), count: 3)

        // Act: the same reps, a new dictionary each time
        let differences = (0..<24).map { _ in
            BestTimes.grid([scale: scaleReps, change: changeReps], calendar: Self.utc)[5]?[
                .morning]?
                .difference
        }

        // Assert
        #expect(Set(differences).count == 1)
    }

    /// One rep says little: a slot leans its color toward usual by how
    /// few reps it has, all the way from 10.
    @Test(arguments: [(1, 0.1), (5, 0.5), (10, 1.0), (40, 1.0)])
    func aSlotLeansByHowManyRepsItHas(reps: Int, share: Double) {
        // Arrange
        let slot = BestTimes.Slot(
            reps: reps, cleanReps: reps, difference: 0.2, days: 1, chanceSpread: 0)

        // Act
        let leaning = slot.leaning

        // Assert
        #expect(abs(leaning - 0.2 * share) < 1e-12)
    }

    /// One rep and forty at 100% clean say very different things.
    @Test func eachSlotCountsItsReps() throws {
        // Arrange: three reps in the morning, one in the evening
        let calendar = Self.utc
        let (morning, evening) = (Self.morning, Self.evening)
        let reps: [PracticeItem?: [BestTimes.Rep]] = [
            nil: [true, true, false].map { BestTimes.Rep(at: morning, isClean: $0) }
                + [BestTimes.Rep(at: evening, isClean: true)]
        ]

        // Act
        let grid = BestTimes.grid(reps, calendar: calendar)

        // Assert
        let thursday = try #require(grid[5])
        #expect(thursday[.morning]?.reps == 3)
        #expect(thursday[.evening]?.reps == 1)
    }
}

extension BestTimesTests {
    /// The grid's columns run from the first day of the week the Mac is
    /// set to, as its calendar's weeks do, never from Sunday alone.
    @Test(arguments: [
        (1, [1, 2, 3, 4, 5, 6, 7]), (2, [2, 3, 4, 5, 6, 7, 1]), (7, [7, 1, 2, 3, 4, 5, 6]),
    ])
    func theWeekdaysRunFromTheFirstDayOfTheWeek(firstWeekday: Int, weekdays: [Int]) {
        // Arrange
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = firstWeekday

        // Act
        let ordered = BestTimes.weekdays(in: calendar)

        // Assert
        #expect(ordered == weekdays)
    }

    /// A hard scale only ever played at night and an easy song only in
    /// the morning say what was played, not when practice goes better.
    @Test func eachRepIsReadAgainstItsOwnItemsUsualShare() throws {
        // Arrange
        let calendar = Self.utc
        let (morning, evening) = (Self.morning, Self.evening)
        let easy = PracticeItem.section(id: .verse)
        let hard = PracticeItem.scale(id: "A-minorPentatonic-1")
        let reps: [PracticeItem?: [BestTimes.Rep]] = [
            easy: [
                BestTimes.Rep(at: morning, isClean: true),
                BestTimes.Rep(at: morning, isClean: true),
            ],
            hard: [
                BestTimes.Rep(at: evening, isClean: false),
                BestTimes.Rep(at: evening, isClean: false),
            ],
        ]

        // Act
        let grid = BestTimes.grid(reps, calendar: calendar)

        // Assert: both as clean as their items usually are, so alike
        let thursday = try #require(grid[5])
        #expect(thursday[.morning]?.difference == 0)
        #expect(thursday[.evening]?.difference == 0)
    }
}

/// When You Play Cleanest names a time only on evidence: reps on 3 days
/// or more, 20 or more, and cleaner than usual by 10 points and by twice
/// what chance alone gives. Under the earlier rule, 10 reps 10 points
/// cleaner, the best of up to 28 slots, players with no time of day
/// cleaner than another had one named most months.
struct BestTimesEvidenceTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Monday, January 5, 2026, at midnight in UTC.
    private static let first = Date(timeIntervalSince1970: 1_767_571_200)

    /// Three pieces, usually clean 85%, 70% and 95% of the time.
    private static let pieces: [(item: PracticeItem?, clean: Double)] = [
        (.section(id: .verse), 0.85), (.scale(id: "A-minorPentatonic-1"), 0.7),
        (.change(id: "G-C"), 0.95),
    ]

    /// When each part of the day's sittings start, in hours.
    private static let hours: [BestTimes.PartOfDay: Double] = [
        .morning: 8, .afternoon: 14, .evening: 19, .lateNight: 23,
    ]

    /// A player's reps over `days` days: on 4 days in 5, one or two
    /// sittings, a morning, afternoon, evening or late night (3:1:5:1),
    /// each sitting's form some points either way (a standard deviation
    /// of 5), each piece played 6 to 14 times in 3 sittings of 5. Friday
    /// evenings are `fridayEvenings` cleaner; otherwise no time of day is.
    private static func player(
        days: Int, seed: UInt64, fridayEvenings: Double = 0
    ) -> [PracticeItem?: [BestTimes.Rep]] {
        var random = SeededGenerator(seed: seed)
        var reps: [PracticeItem?: [BestTimes.Rep]] = [:]
        let parts: [BestTimes.PartOfDay] = [
            .morning, .morning, .morning, .afternoon, .evening, .evening, .evening, .evening,
            .evening, .lateNight,
        ]
        for offset in 0..<days where Int.random(in: 0..<5, using: &random) > 0 {
            for _ in 0..<Int.random(in: 1...2, using: &random) {
                let part = parts[Int.random(in: parts.indices, using: &random)]
                let isFridayEvening = offset % 7 == 4 && part == .evening
                let form =
                    gaussian(&random) * 0.05 + (isFridayEvening ? fridayEvenings : 0)
                var at = first + Double(offset) * 86_400 + (hours[part] ?? 0) * 3_600
                for piece in pieces where Int.random(in: 0..<5, using: &random) < 3 {
                    let chance = min(max(piece.clean + form, 0), 1)
                    for _ in 0..<Int.random(in: 6...14, using: &random) {
                        let isClean = Double.random(in: 0..<1, using: &random) < chance
                        reps[piece.item, default: []].append(
                            BestTimes.Rep(at: at, isClean: isClean))
                        at += 40
                    }
                }
            }
        }
        return reps
    }

    /// A number from the standard normal distribution (Box–Muller).
    private static func gaussian(_ random: inout SeededGenerator) -> Double {
        let first = Double.random(in: Double.ulpOfOne..<1, using: &random)
        let second = Double.random(in: 0..<1, using: &random)
        return (-2 * log(first)).squareRoot() * cos(2 * .pi * second)
    }

    /// `hour` o'clock `day` days after the first.
    private static func at(day: Int, hour: Double) -> Date {
        first + Double(day) * 86_400 + hour * 3_600
    }

    /// The time `reps` go cleanest, if one is named.
    private static func cleanest(
        _ reps: [PracticeItem?: [BestTimes.Rep]]
    ) -> (weekday: Int, part: BestTimes.PartOfDay)? {
        BestTimes.cleanest(in: BestTimes.grid(reps, calendar: calendar))
    }

    @Test(arguments: [7, 30])
    func noTimeIsNamedForAPlayerNoTimeOfDayIsCleanerFor(days: Int) {
        // Arrange
        let players = (0..<UInt64(200)).map { Self.player(days: days, seed: $0) }

        // Act
        let named = players.count { Self.cleanest($0) != nil }

        // Assert: none in 90% or more of them, and none over 7 days,
        // where every time of the week is one day
        #expect(named <= (days == 7 ? 0 : 20))
    }

    /// 24 reps in one evening, every one clean against a usual 7 in 10,
    /// are one evening's form, not a habit.
    @Test func oneEveningsRepsAreNeverNamed() {
        // Arrange: five weeks of weekday mornings, 7 of 10 clean; then
        // one Friday evening, 24 of 24
        var reps: [BestTimes.Rep] = []
        for offset in 0..<35 where offset % 7 < 5 {
            let morning = Self.at(day: offset, hour: 8)
            reps += (0..<10).map { BestTimes.Rep(at: morning + Double($0) * 40, isClean: $0 < 7) }
        }
        let fridayEvening = Self.at(day: 4, hour: 19)
        reps += (0..<24).map { BestTimes.Rep(at: fridayEvening + Double($0) * 40, isClean: true) }

        // Act
        let cleanest = Self.cleanest([.section(id: .verse): reps])

        // Assert
        #expect(cleanest == nil)
    }

    /// Friday evenings 15 points cleaner, 12 weeks of them, are named.
    @Test func aRealHabitIsNamed() throws {
        // Arrange: each evening 20 reps, 14 clean; Fridays' 17
        var reps: [BestTimes.Rep] = []
        for offset in 0..<84 {
            let (evening, clean) = (Self.at(day: offset, hour: 19), offset % 7 == 4 ? 17 : 14)
            reps += (0..<20).map {
                BestTimes.Rep(at: evening + Double($0) * 40, isClean: $0 < clean)
            }
        }

        // Act
        let cleanest = try #require(Self.cleanest([.section(id: .verse): reps]))

        // Assert
        #expect(cleanest.weekday == 6)
        #expect(cleanest.part == .evening)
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
