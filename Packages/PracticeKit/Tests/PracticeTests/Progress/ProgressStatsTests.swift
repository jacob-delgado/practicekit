import Foundation
import Practice
import PracticeVocabulary
import Testing

struct TrendTests {
    private static let usual = [100.0, 104, 96, 102, 98, 100]

    @Test func tooFewDaysIsNotEnoughYet() {
        // Act & Assert
        #expect(Trend.compare(recent: [120, 125], before: Self.usual) == .notEnoughYet)
        #expect(Trend.compare(recent: [120, 125, 130], before: [100, 100]) == .notEnoughYet)
    }

    @Test func withinTheUsualUpsAndDownsIsAboutTheSame() {
        // Act & Assert
        #expect(Trend.compare(recent: [101, 99, 102], before: Self.usual) == .aboutTheSame)
    }

    @Test func wellAboveTheUsualIsClearlyBetter() {
        // Act & Assert
        #expect(Trend.compare(recent: [112, 115, 114], before: Self.usual) == .clearlyBetter)
    }

    @Test func aLittleAboveIsBetter() {
        // Act & Assert: the usual spread is about 2.8
        #expect(Trend.compare(recent: [104, 104, 105], before: Self.usual) == .better)
    }

    @Test func belowIsSaidPlainly() {
        // Act & Assert
        #expect(Trend.compare(recent: [90, 91, 92], before: Self.usual) == .lower)
    }

    @Test func aFlatHistoryStillNeedsARealChange() {
        // Act & Assert: identical days before; one more BPM is not "clearly better"
        #expect(
            Trend.compare(recent: [81, 81, 81], before: Array(repeating: 80, count: 6))
                == .aboutTheSame)
    }
}

struct GettingBetterTests {
    private static let verse = PracticeItem.section(id: .verse)
    private static let scale = PracticeItem.scale(id: "A-minorPentatonic-1")
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func eachItemsTempoIsAShareOfItsOwnAverageBefore() {
        // Arrange: the verse at 100 then 110; the scale at 60 then 66
        let before = [Self.verse: [100, 100], Self.scale: [60, 60]]
        let recent = [Self.verse: [110], Self.scale: [66]]

        // Act
        let shares = GettingBetter.sharesOfOwnAverage(recent: recent, before: before)

        // Assert: both 10% faster, so alike, whatever their tempo
        #expect(shares.recent.map { ($0 * 100).rounded() } == [110, 110])
        #expect(shares.before == [1, 1, 1, 1])
    }

    /// Held on `days` (raw values), at 100 BPM.
    private static func held(on days: [Int]) -> [DayNumber: Int] {
        Dictionary(
            uniqueKeysWithValues: days.compactMap { DayNumber(rawValue: $0) }.map { ($0, 100) })
    }

    /// The floor is days: a song, its verse and a scale held on one evening
    /// are one day, as design.md counts them, not three.
    @Test(arguments: [
        ([[10], [10], [10]], 1, Trend.notEnoughYet),
        ([[10], [11], [12]], 3, Trend.aboutTheSame),
        ([[10, 11, 12], [10, 11, 12], [12]], 3, Trend.aboutTheSame),
    ])
    func eachDayHeldGivesOneValue(recentDays: [[Int]], days: Int, trend: Trend) {
        // Arrange: three items held on five earlier days each, and on
        // `recentDays` each in the last 7 days, all at 100 BPM
        let items = [Self.verse, Self.scale, .song(SongID())]
        let before = Dictionary(
            uniqueKeysWithValues: items.map { ($0, Self.held(on: [1, 2, 3, 4, 5])) })
        let recent = Dictionary(
            uniqueKeysWithValues: zip(items, recentDays).map { ($0, Self.held(on: $1)) })

        // Act
        let shares = GettingBetter.dailySharesOfOwnAverage(recent: recent, before: before)

        // Assert
        #expect(shares.recent.count == days)
        #expect(shares.before.count == 5)
        #expect(Trend.compare(recent: shares.recent, before: shares.before) == trend)
    }

    /// Each day's value is the shares of its items' own earlier average,
    /// averaged: a day of the verse 10% up and the scale 30% up is 20% up.
    @Test func eachDaysValueAveragesItsItemsShares() throws {
        // Arrange
        let day = try #require(DayNumber(rawValue: 10))
        let before = [Self.verse: Self.held(on: [1, 2]), Self.scale: Self.held(on: [1, 2])]
        let recent = [Self.verse: [day: 110], Self.scale: [day: 130]]

        // Act
        let shares = GettingBetter.dailySharesOfOwnAverage(recent: recent, before: before)

        // Assert
        #expect(shares.recent.map { ($0 * 100).rounded() } == [120])
        #expect(shares.before == [1, 1])
    }

    /// What starts a measure of the same items in both spans, when no
    /// item is in both: one from the 30 days before, done again; one done
    /// only lately, done again once it is a week old; or a first one.
    @Test(arguments: [
        ([Int](), false, GettingBetter.ToStart.first),
        ([], true, .again),
        ([12, 10], true, .again),
        (
            [12, 10], false,
            DayNumber(rawValue: 10).map(GettingBetter.ToStart.againAWeekAfter) ?? .first
        ),
    ])
    func whatStartsAMeasureFollowsWhichSpanHasItems(
        recentDays: [Int], anyBefore: Bool, toStart: GettingBetter.ToStart
    ) {
        // Act
        let start = GettingBetter.toStart(
            recentDays: recentDays.compactMap { DayNumber(rawValue: $0) }, anyBefore: anyBefore)

        // Assert
        #expect(start == toStart)
    }

    @Test func anItemPlayedInOnlyOneSpanDoesntCount() {
        // Arrange: the scale only recently, at a tempo the verse never reached
        let before = [Self.verse: [100, 100]]
        let recent = [Self.verse: [100], Self.scale: [200]]

        // Act
        let shares = GettingBetter.sharesOfOwnAverage(recent: recent, before: before)

        // Assert
        #expect(shares.recent == [1])
        #expect(shares.before == [1, 1])
    }

    /// A hard new change drilled only this week, slower than the pair
    /// drilled all month, isn't read as the old pair getting worse.
    @Test func chordChangesCompareEachPairWithItsOwnEarlierDrills() {
        // Arrange: G to C at 20 then 24 a minute; Bm to F♯m new, at 8
        let before = ["G→C": [20, 20]]
        let recent = ["G→C": [24], "Bm→F♯m": [8]]

        // Act
        let shares = GettingBetter.sharesOfOwnAverage(recent: recent, before: before)

        // Assert: G to C alone, 20% up
        #expect(shares.recent.map { ($0 * 100).rounded() } == [120])
        #expect(shares.before == [1, 1])
    }

    @Test func eachDaySharesTheCardsRightTheFirstTimeTheyCameUp() {
        // Arrange: day one, G missed then right, D right; day two, G right
        let calendar = Calendar(identifier: .gregorian)
        let answers = [
            GettingBetter.Answer(cardID: "G", at: Self.noon, wasRight: false),
            GettingBetter.Answer(cardID: "G", at: Self.noon + 60, wasRight: true),
            GettingBetter.Answer(cardID: "D", at: Self.noon + 120, wasRight: true),
            GettingBetter.Answer(cardID: "G", at: Self.noon + 86_400, wasRight: true),
        ]

        // Act
        let shares = GettingBetter.rightFirstTime(answers, calendar: calendar)

        // Assert: half on day one (G's second try doesn't count), all on day two
        #expect(shares == [0.5, 1])
    }
}

struct StreakTests {
    /// Day `number` of the streak's days, from November 25, 2026: the
    /// days count on past the month's end.
    private static func day(_ number: Int) throws -> DayNumber {
        try #require(DayNumber(rawValue: 9_458 + number))
    }

    /// The streak of the days `practiced` as of day `today`.
    private static func streak(
        _ practiced: [Int], today: Int
    ) throws -> (current: Int, longest: Int) {
        Streak.days(practiced: Set(try practiced.map(day)), today: try day(today))
    }

    @Test func missingOneDayKeepsTheRun() throws {
        // Act: days 1, 2, 4, 5 (3 missed), today is 5
        let streak = try Self.streak([1, 2, 4, 5], today: 5)

        // Assert: four practice days in a row by the rule
        #expect(streak.current == 4 && streak.longest == 4)
    }

    @Test func missingTwoDaysEndsIt() throws {
        // Act: days 1, 2, then 5, 6
        let streak = try Self.streak([1, 2, 5, 6], today: 6)

        // Assert
        #expect(streak.current == 2 && streak.longest == 2)
    }

    @Test func practicingEveryOtherDayEndsTheRunAtItsSecondMiss() throws {
        // Act: days 1, 3, 5 and 7; 2 and 4 missed within a week, then 6
        let streak = try Self.streak([1, 3, 5, 7], today: 7)

        // Assert: 1 and 3, ended by the miss on 4; then 5 and 7
        #expect(streak.current == 2 && streak.longest == 2)
    }

    @Test func oneDayOffAWeekKeepsTheRun() throws {
        // Act: days 1 to 14 but 3 and 10, a week apart
        let streak = try Self.streak((1...14).filter { $0 != 3 && $0 != 10 }, today: 14)

        // Assert
        #expect(streak.current == 12 && streak.longest == 12)
    }

    @Test func twoDaysOffInAWeekEndTheRun() throws {
        // Act: days 1 to 10 but 3 and 8, five days apart
        let streak = try Self.streak((1...10).filter { $0 != 3 && $0 != 8 }, today: 10)

        // Assert: 1, 2, 4, 5, 6 and 7, ended on 8; then 9 and 10
        #expect(streak.current == 2 && streak.longest == 6)
    }

    @Test func todayIsNotMissedBeforeItEnds() throws {
        // Act: days 1 and 2 practiced, 3 missed, today 4 not yet
        let streak = try Self.streak([1, 2], today: 4)

        // Assert
        #expect(streak.current == 2)
    }

    @Test func aRunLongPastIsOnlyTheLongest() throws {
        // Act
        let streak = try Self.streak([1, 2, 3], today: 10)

        // Assert
        #expect(streak.current == 0 && streak.longest == 3)
    }

    /// A sitting kept on a day after today's here, as one begun in Tokyo
    /// is, read in Los Angeles the evening before: the streak runs to it.
    @Test(arguments: [([2], 1, 1), ([1, 2, 3], 2, 3), ([1, 3], 2, 2)])
    func aDayKeptAfterTodayCountsInTheStreak(
        practiced: [Int], today: Int, run: Int
    ) throws {
        // Act
        let streak = try Self.streak(practiced, today: today)

        // Assert
        #expect(streak == (run, run))
    }

    @Test func noPracticeIsNoStreak() throws {
        // Act
        let streak = try Self.streak([], today: 1)

        // Assert
        #expect(streak == (0, 0))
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

    /// The time named cleanest has reps enough on days enough to say so,
    /// and went clean enough past usual to be worth saying, by more than
    /// chance alone gives.
    @Test func theCleanestSlotHasRepsEnoughAndStandsOut() {
        // Arrange: Monday evening 30 points up on 4 reps; Tuesday morning
        // 12 up on 12; Wednesday 25 up on 30 reps on 2 days; Thursday 11
        // up on 20, twice its chance spread 16; Friday 20 up on 20 on 4
        // days; Saturday 8 up on 40
        let grid: [Int: [BestTimes.PartOfDay: BestTimes.Slot]] = [
            2: [.evening: Self.slot(reps: 4, cleanReps: 4, difference: 0.3)],
            3: [.morning: Self.slot(reps: 12, cleanReps: 11, difference: 0.12)],
            4: [.evening: Self.slot(reps: 30, cleanReps: 30, difference: 0.25, days: 2)],
            5: [.evening: Self.slot(reps: 20, cleanReps: 17, difference: 0.11, spread: 0.08)],
            6: [.lateNight: Self.slot(reps: 20, cleanReps: 19, difference: 0.2)],
            7: [.afternoon: Self.slot(reps: 40, cleanReps: 36, difference: 0.08)],
        ]

        // Act
        let cleanest = BestTimes.cleanest(in: grid)

        // Assert
        #expect(cleanest?.weekday == 6)
        #expect(cleanest?.part == .lateNight)
    }

    @Test func noSlotIsCleanestWhenNoneStandsOut() {
        // Arrange: 30 points up on 4 reps, and 8 up on 40
        let grid: [Int: [BestTimes.PartOfDay: BestTimes.Slot]] = [
            2: [.evening: Self.slot(reps: 4, cleanReps: 4, difference: 0.3)],
            7: [.afternoon: Self.slot(reps: 40, cleanReps: 36, difference: 0.08)],
        ]

        // Act
        let cleanest = BestTimes.cleanest(in: grid)

        // Assert
        #expect(cleanest == nil)
    }
}

extension BestTimesTests {
    /// A slot of `reps` on `days` days, `cleanReps` clean, `difference`
    /// from usual, which chance alone moves `spread` either way.
    private static func slot(
        reps: Int, cleanReps: Int, difference: Double, days: Int = 4, spread: Double = 0.05
    ) -> BestTimes.Slot {
        BestTimes.Slot(
            reps: reps, cleanReps: cleanReps, difference: difference, days: days,
            chanceSpread: spread)
    }
}

struct PaceCountTests {
    @Test func stepsAreCountedByPace() {
        // Act
        let counts = StepPace.counts([(120, 125), (120, 200), (300, 100), (60, 61)])

        // Assert
        #expect(counts == [.onTime: 2, .over: 1, .early: 1])
    }
}

struct NoticedTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.

    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)

    /// The day `offset` days after Monday.
    private static func day(_ offset: Int) -> DayNumber {
        DayNumber(monday + Double(offset) * 86_400, in: calendar)
    }

    /// `count` reps in a session on `day` (days after Monday), at `hour`
    /// of it, past 24 for a sitting played past midnight, the first
    /// `clean` of them clean.
    private static func reps(
        _ count: Int, clean: Int, day: Int = 0, hour: Double = 18, cold: Bool = false
    ) -> [Noticed.Rep] {
        (0..<count).map { index in
            Noticed.Rep(
                at: monday + Double(day) * 86_400 + hour * 3_600 + Double(index),
                day: Self.day(day), isClean: index < clean, isColdRun: cold)
        }
    }

    @Test func lateNightsAreNoticedWhenTheyGoWorse() {
        // Arrange: 20 late reps, 10 clean; 40 evening reps, 32 clean
        let reps = Self.reps(20, clean: 10, hour: 23) + Self.reps(40, clean: 32, hour: 18)

        // Act
        let finding = Noticed.lateNights(reps, calendar: Self.calendar)

        // Assert: the shares, and what they are built from
        #expect(
            finding
                == "Late at night, 50% of your reps are clean, against 80% the rest of the day (from 20 late reps and 40 others)."
        )
    }

    @Test func aSmallDifferenceOrTooFewRepsSaysNothing() {
        // Arrange: close shares; then too few late reps
        let close = Self.reps(20, clean: 15, hour: 23) + Self.reps(40, clean: 32, hour: 18)
        let few = Self.reps(5, clean: 0, hour: 23) + Self.reps(40, clean: 32, hour: 18)

        // Act & Assert
        #expect(Noticed.lateNights(close, calendar: Self.calendar) == nil)
        #expect(Noticed.lateNights(few, calendar: Self.calendar) == nil)
    }

    @Test func coldRunsAfterDaysOffAreComparedWithCloseTogether() {
        // Arrange: practice on days 0, 1, 2 (a day or less off), then days
        // 5, 8, 11 (two or more off); each day 3 cold runs
        let close = [0, 1, 2].flatMap { Self.reps(3, clean: 3, day: $0, cold: true) }
        let apart = [5, 8, 11].flatMap { Self.reps(3, clean: 1, day: $0, cold: true) }

        // Act
        let finding = Noticed.breaks(close + apart)

        // Assert: day 0 has no day before it, so it doesn't count
        #expect(
            finding
                == "After two or more days off, 33% of your cold runs are clean, against 100% after a day or less (from 9 and 6 cold runs)."
        )
    }

    @Test func aSittingPastMidnightIsOnePracticeDay() {
        // Arrange: a sitting begun late on day 0, its cold runs before
        // midnight and the rest after; cold runs on days 3 and 8, two or
        // more days off, and on days 4 and 5, a day or less
        let late =
            Self.reps(3, clean: 3, hour: 23.75, cold: true) + Self.reps(5, clean: 5, hour: 24.25)
        let apart = [3, 8].flatMap { Self.reps(3, clean: 1, day: $0, cold: true) }
        let close = [4, 5].flatMap { Self.reps(3, clean: 3, day: $0, cold: true) }

        // Act
        let finding = Noticed.breaks(late + apart + close)

        // Assert: day 3 comes after two days off, the late sitting being
        // day 0's alone
        #expect(
            finding
                == "After two or more days off, 33% of your cold runs are clean, against 100% after a day or less (from 6 and 6 cold runs)."
        )
    }

    @Test func theWeekAfterALessonIsComparedWithTheWeekBefore() {
        // Arrange: a lesson on day 7; 20 reps before it, 10 clean; 20 after,
        // 18 clean
        let before = Self.reps(20, clean: 10, day: 3)
        let after = Self.reps(20, clean: 18, day: 9)

        // Act
        let finding = Noticed.lessons(before + after, lessonDays: [Self.day(7)])

        // Assert
        #expect(
            finding
                == "In the week after a lesson, 90% of your reps are clean, against 50% in the week before (from 20 and 20 reps)."
        )
    }

    @Test func aSittingPastMidnightIntoALessonDayIsInTheWeekBefore() {
        // Arrange: a lesson on day 7; 10 reps on day 3, 5 clean, and 10 in
        // a sitting begun late on day 6 and played past midnight, 5 clean;
        // 20 on day 9, 18 clean
        let before = Self.reps(10, clean: 5, day: 3) + Self.reps(10, clean: 5, day: 6, hour: 24.25)
        let after = Self.reps(20, clean: 18, day: 9)

        // Act
        let finding = Noticed.lessons(before + after, lessonDays: [Self.day(7)])

        // Assert: the late sitting's reps are day 6's
        #expect(
            finding
                == "In the week after a lesson, 90% of your reps are clean, against 50% in the week before (from 20 and 20 reps)."
        )
    }

    /// A warm rep on the first day, at `at`.
    private static func warmRep(at: Date, isClean: Bool) -> Noticed.Rep {
        Noticed.Rep(at: at, day: day(0), isClean: isClean, isColdRun: false)
    }

    @Test func aRepOnTheEdgeOfTheMinutesCountsWhereTheyBegin() {
        // Arrange: slowing down at 6:30 PM; 20 reps inside the ten minutes
        // before, 6 clean, and 20 inside the ten after, 16 clean; a rep on
        // each edge: ten minutes before, clean, at the slow-down, missed,
        // and ten minutes after, clean
        let slowed = Self.monday + 18.5 * 3_600
        let inside: [Noticed.Rep] = (0..<20).flatMap { (index: Int) -> [Noticed.Rep] in
            let offset = Double(index) * 20
            return [
                Self.warmRep(at: slowed - 590 + offset, isClean: index < 6),
                Self.warmRep(at: slowed + 10 + offset, isClean: index < 16),
            ]
        }
        let window = Noticed.slowDownWindow
        let edges = [
            Self.warmRep(at: slowed - window, isClean: true),
            Self.warmRep(at: slowed, isClean: false),
            Self.warmRep(at: slowed + window, isClean: true),
        ]

        // Act
        let finding = Noticed.slowingDown(edges + inside, slowDowns: [slowed])

        // Assert: the first edge is the minutes before's, the second the
        // minutes after's, and the third neither's
        #expect(
            finding
                == "After slowing down, 76% of your reps were clean, against 33% in the minutes before (from 21 and 21 reps)."
        )
    }

    @Test func slowingDownIsComparedWithTheMinutesJustBefore() {
        // Arrange: slowing down at 6:30 PM; 20 reps in the ten minutes
        // before, 6 clean; 20 in the ten after, 16 clean; one an hour later
        let slowed = Self.monday + 18.5 * 3_600
        let before = (0..<20).map {
            Noticed.Rep(
                at: slowed - 590 + Double($0) * 20, day: Self.day(0), isClean: $0 < 6,
                isColdRun: false)
        }
        let after = (0..<20).map {
            Noticed.Rep(
                at: slowed + 10 + Double($0) * 20, day: Self.day(0), isClean: $0 < 16,
                isColdRun: false)
        }
        let later = [
            Noticed.Rep(at: slowed + 3_600, day: Self.day(0), isClean: false, isColdRun: false)
        ]

        // Act
        let finding = Noticed.slowingDown(before + after + later, slowDowns: [slowed])

        // Assert
        #expect(
            finding
                == "After slowing down, 80% of your reps were clean, against 30% in the minutes before (from 20 and 20 reps)."
        )
    }
}
