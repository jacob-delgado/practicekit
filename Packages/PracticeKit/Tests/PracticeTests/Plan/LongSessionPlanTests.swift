import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// Plans past half an hour: stretches with breaks between, and past an
/// hour and a half, two sittings or one with a long break.
struct LongSessionPlanTests {
    private static let song = SongFocus.whole(songA)

    @Test(arguments: [(31, 1), (45, 1), (60, 1), (61, 2), (90, 2), (91, 2), (180, 5)])
    func longSessionsSplitIntoEvenStretchesOfAtMostHalfAnHour(minutes: Int, breaks: Int) throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        let rules = PracticeRules()

        // Act
        let plan = try SessionPlan.suggest(minutes: minutes, focus: focus, rules: rules)

        // Assert: the breaks split the practice into even stretches no
        // longer than the rules' longest, thirty minutes
        #expect(rules.longestStretchMinutes == 30)
        #expect(plan.filter { $0.step == .rest }.count == breaks)
        var stretch = 0
        for step in plan {
            if step.step == .rest {
                #expect(stretch <= rules.longestStretchMinutes)
                stretch = 0
            } else {
                stretch += step.minutes
            }
        }
        #expect(stretch <= rules.longestStretchMinutes)
    }

    @Test(arguments: [91, 120, 180])
    func aDayPastAnHourAndAHalfInOneSittingTakesARealBreakNearTheHour(minutes: Int) throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)

        // Act
        let plan = try SessionPlan.suggest(minutes: minutes, focus: focus)

        // Assert: one long break, nearest an hour in, the others short,
        // and still all the day's minutes
        let breaks = plan.indices.filter { plan[$0].step == .rest }
        let long = breaks.filter { plan[$0].minutes == SessionPlan.longBreakMinutes }
        #expect(long.count == 1)
        #expect(breaks.filter { plan[$0].minutes == 5 }.count == breaks.count - 1)
        let startsAt = plan.prefix(long.first ?? 0).map(\.minutes).reduce(0, +)
        #expect((45...75).contains(startsAt))
        #expect(plan.map(\.minutes).reduce(0, +) == minutes)
    }

    @Test func theLongBreaksExtraMinutesDontAddABreak() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)

        // Act
        let plan = try SessionPlan.suggest(minutes: 91, focus: focus)

        // Assert: three stretches of at most half an hour, as 90 minutes
        // has, the second break the long one
        #expect(plan.filter { $0.step == .rest }.map(\.minutes) == [5, 20])
    }

    @Test(arguments: [true, false])
    func aLongDayInOneSittingTakesTheLongBreakOnlyWithBreaksOn(takesBreaks: Bool) throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        var rules = PracticeRules()
        rules.takesBreaks = takesBreaks
        let plan = try SessionPlan.suggest(minutes: 120, focus: focus, rules: rules)

        // Act & Assert
        #expect(SessionPlan.hasLongBreak(plan) == takesBreaks)
    }

    @Test func aSessionUpToAnHourAndAHalfTakesOnlyShortBreaks() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)

        // Act
        let plan = try SessionPlan.suggest(minutes: 90, focus: focus)

        // Assert
        #expect(plan.filter { $0.step == .rest }.map(\.minutes) == [5, 5])
    }

    @Test func aLongSessionTunesOnceAndClosesOnce() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        try focus.choose(.warmUp)

        // Act
        let plan = try SessionPlan.suggest(minutes: 60, focus: focus)

        // Assert
        #expect(plan.first?.step == .tune)
        #expect(plan.filter { $0.step == .tune }.count == 1)
        #expect(plan.filter { $0.step == .drill(.warmUp) }.count == 1)
        #expect(plan.filter { $0.step == .song(Self.song) }.count == 1)
        #expect(plan.filter { $0.step == .putBackTogether(songA) }.count == 1)
        #expect(plan.last?.step == .eyesClosed(Self.song))
    }

    @Test func aLongPlansLastStretchPutsAPartBackIntoTheWholeSong() throws {
        // Arrange
        let chorus = SongFocus.Part(id: "chorus", name: "Chorus", seconds: 40...65)
        let part = SongFocus.part(songA, chorus)
        var focus = PracticeFocus()
        focus.choose(part)

        // Act
        let plan = try SessionPlan.suggest(minutes: 60, focus: focus)

        // Assert: the first stretch on the part, the last on the whole
        // song played through, then the review, then the part with eyes
        // closed
        let stretches = plan.split { $0.step == .rest }.map { $0.map(\.step) }
        #expect(stretches.count == 2)
        #expect(stretches.first?.contains(.song(part)) == true)
        #expect(
            stretches.last?.suffix(3) == [
                .putBackTogether(songA), .review, .eyesClosed(part),
            ])
    }

    @Test func aPlanInOneStretchPlaysTheSongAsChosen() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)

        // Act
        let plan = try SessionPlan.suggest(minutes: 30, focus: focus)

        // Assert
        #expect(plan.contains { $0.step == .song(Self.song) })
        #expect(!plan.contains { $0.step == .putBackTogether(songA) })
    }

    @Test(arguments: [(30, [30]), (90, [90]), (91, [46, 45]), (120, [60, 60]), (180, [90, 90])])
    func pastAnHourAndAHalfIsTwoSittings(minutes: Int, sittings: [Int]) {
        // Act & Assert
        #expect(SessionPlan.sittings(of: minutes) == sittings)
    }

    @Test func aMiddleStretchGivesTheDrillsTimeToTheSongAndTheReview() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        try focus.choose(.scale(.nextOnPath))
        try focus.choose(.changes(.fromSong))

        // Act
        let plan = try SessionPlan.suggest(minutes: 90, focus: focus)

        // Assert: the drills open and close, before the song, the first
        // stretch's cold run kept apart from its changes; the middle is the
        // part missed most and the review, which the last then leaves out,
        // ending on the scale from memory and the song put back together
        let song = Self.song
        let (scale, changes) = (
            PracticeStep.drill(.scale(.nextOnPath)), PracticeStep.drill(.changes(.fromSong))
        )
        let stretches = plan.split { $0.step == .rest }.map { $0.map(\.step) }
        #expect(
            stretches == [
                [.tune, .hearIt(song), scale, .coldRun(song), changes, .song(song)],
                [.partMissedMost(song), .review],
                [
                    .scaleFromMemory(.nextOnPath), changes, .putBackTogether(songA),
                    .eyesClosed(song),
                ],
            ])
    }

    @Test func aPartChosenForTheDayStaysInTheMiddleStretch() throws {
        // Arrange
        var focus = PracticeFocus()
        let verse = SongFocus.Part(id: "verse-id", name: "Verse", seconds: 10...30)
        focus.choose(.part(songA, verse))

        // Act
        let plan = try SessionPlan.suggest(minutes: 90, focus: focus)

        // Assert: the person's part, not one missed most
        let middle = plan.split { $0.step == .rest }.map { $0.map(\.step) }[1]
        #expect(middle.first == .song(.part(songA, verse)))
    }

    @Test func aLongPlansLastStretchPlaysTheScaleFromMemory() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        try focus.choose(.scale(.nextOnPath))

        // Act
        let plan = try SessionPlan.suggest(minutes: 60, focus: focus)

        // Assert: the first stretch works on it, the last recalls it
        let stretches = plan.split { $0.step == .rest }.map { $0.map(\.step) }
        #expect(stretches.first?.contains(.drill(.scale(.nextOnPath))) == true)
        #expect(stretches.last?.contains(.scaleFromMemory(.nextOnPath)) == true)
        #expect(stretches.last?.contains(.drill(.scale(.nextOnPath))) == false)
    }

    @Test func withoutASongEveryStretchKeepsItsDrills() throws {
        // Arrange
        var focus = PracticeFocus()
        try focus.choose(.scale(.nextOnPath))

        // Act
        let plan = try SessionPlan.suggest(minutes: 90, focus: focus)

        // Assert: the scale's own work in each, a day of it
        let stretches = plan.split { $0.step == .rest }.map { $0.map(\.step) }
        #expect(stretches.count == 3)
        #expect(stretches.allSatisfy { $0.contains(.drill(.scale(.nextOnPath))) })
    }

    @Test func turningBreaksOffKeepsOneStretch() throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        var rules = PracticeRules()
        rules.takesBreaks = false

        // Act
        let plan = try SessionPlan.suggest(minutes: 45, focus: focus, rules: rules)

        // Assert
        #expect(!plan.contains { $0.step == .rest })
    }

    @Test(arguments: [(30, "30-minute"), (60, "1-hour"), (90, "90-minute"), (120, "2-hour")])
    func aLengthStandingAloneReadsWholeHoursAsHours(minutes: Int, name: String) {
        // Act & Assert
        #expect(SessionPlan.lengthName(minutes: minutes) == name)
    }
}
