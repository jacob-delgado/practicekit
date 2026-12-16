import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// The review sized to its song: its length at the tempo played, and a
/// minute to set it up, the extra from the song's reps in its stretch.
struct ReviewLengthTests {
    private static let song = SongFocus.whole(songA)

    /// Every item chosen: the plan at its fullest, the review's minutes
    /// at their fewest.
    private static func everything() throws -> PracticeFocus {
        var focus = PracticeFocus()
        focus.choose(song)
        try focus.choose(.warmUp)
        try focus.choose(.scale(.nextOnPath))
        try focus.choose(.changes(.fromSong))
        return focus
    }

    /// The minutes of the step of `kind` in `plan`; for the song, its
    /// reps, not its cold run alone.
    private static func minutes(of kind: StepKind, in plan: [PlannedStep]) throws -> Int {
        try #require(plan.first { $0.kind == kind && $0.step != .coldRun(song) }).minutes
    }

    @Test(arguments: [(200.0, 5), (330.0, 7), (59.0, 2)])
    func aRunThroughTakesTheSongsMinutesAndOneToSetUp(seconds: Double, minutes: Int) {
        // Act
        let length = RunThroughLength(seconds: seconds)

        // Assert
        #expect(length.minutes == minutes)
    }

    @Test func aReviewTakesTheMinutesItsSongNeedsFromTheSongsReps() throws {
        // Arrange: half an hour of everything gives the review 4 minutes
        let focus = try Self.everything()
        let asPlanned = try SessionPlan.suggest(minutes: 30, focus: focus)
        let threeTwenty = RunThroughLength(seconds: 200)

        // Act
        let plan = try SessionPlan.suggest(minutes: 30, focus: focus, reviewLengths: [threeTwenty])

        // Assert: a minute more for the review, a minute fewer of reps
        let reviewBefore = try Self.minutes(of: .review, in: asPlanned)
        #expect(reviewBefore < threeTwenty.minutes)
        #expect(try Self.minutes(of: .review, in: plan) == threeTwenty.minutes)
        #expect(
            try Self.minutes(of: .song, in: plan)
                == Self.minutes(of: .song, in: asPlanned) - (threeTwenty.minutes - reviewBefore))
        #expect(plan.map(\.step) == asPlanned.map(\.step))
        #expect(plan.map(\.minutes).reduce(0, +) == 30)
        let others = { (steps: [PlannedStep]) in
            steps.filter { $0.kind != .review && $0.step != .song(Self.song) }.map(\.minutes)
        }
        #expect(others(plan) == others(asPlanned))
    }

    @Test func aSongTooLongForItsStretchLeavesThePlanAsItWas() throws {
        // Arrange: 11 minutes would leave the song's reps less than half
        let focus = try Self.everything()
        let asPlanned = try SessionPlan.suggest(minutes: 30, focus: focus)

        // Act
        let plan = try SessionPlan.suggest(
            minutes: 30, focus: focus, reviewLengths: [RunThroughLength(seconds: 600)])

        // Assert
        #expect(plan.map(\.minutes) == asPlanned.map(\.minutes))
    }

    @Test func aReviewWithMinutesToSpareKeepsThem() throws {
        // Arrange
        let focus = try Self.everything()
        let asPlanned = try SessionPlan.suggest(minutes: 30, focus: focus)

        // Act
        let plan = try SessionPlan.suggest(
            minutes: 30, focus: focus, reviewLengths: [RunThroughLength(seconds: 50)])

        // Assert
        #expect(plan.map(\.minutes) == asPlanned.map(\.minutes))
    }

    @Test(arguments: [90, 120])
    func eachReviewTakesItsMinutesFromTheSongInItsStretch(minutes: Int) throws {
        // Arrange: a middle stretch, the song and the review, gives the
        // review 11 minutes
        let focus = try Self.everything()
        let asPlanned = try SessionPlan.suggest(minutes: minutes, focus: focus)
        let length = RunThroughLength(seconds: 720)

        // Act
        let plan = try SessionPlan.suggest(minutes: minutes, focus: focus, reviewLengths: [length])

        // Assert: stretch by stretch, the minutes the review gained are
        // the minutes its song lost
        func stretches(_ steps: [PlannedStep]) -> [[PlannedStep]] {
            steps.split { $0.step == .rest }.map(Array.init)
        }
        let pairs = zip(stretches(plan), stretches(asPlanned))
        #expect(pairs.contains { stretch, _ in stretch.contains { $0.kind == .review } })
        for (stretch, before) in pairs where stretch.contains(where: { $0.kind == .review }) {
            let gained =
                try Self.minutes(of: .review, in: stretch) - Self.minutes(of: .review, in: before)
            let lost =
                try Self.minutes(of: .song, in: before) - Self.minutes(of: .song, in: stretch)
            #expect(try Self.minutes(of: .review, in: stretch) >= length.minutes)
            #expect(gained == lost)
        }
    }

    @Test func eachReviewIsGivenItsOwnSongsMinutes() throws {
        // Arrange: two middle stretches, so two reviews, of a song of 12
        // minutes and one of a minute
        let focus = try Self.everything()
        let asPlanned = try SessionPlan.suggest(minutes: 120, focus: focus)
        let lengths = [RunThroughLength(seconds: 720), RunThroughLength(seconds: 60)]

        // Act
        let plan = try SessionPlan.suggest(minutes: 120, focus: focus, reviewLengths: lengths)

        // Assert: the first review takes its long song's minutes; the
        // second keeps the minutes it was planned, more than its song needs
        let reviews = plan.filter { $0.kind == .review }.map(\.minutes)
        let planned = asPlanned.filter { $0.kind == .review }.map(\.minutes)
        #expect(reviews.count == 2)
        #expect(reviews.first ?? 0 >= lengths[0].minutes)
        #expect(reviews.last == planned.last)
    }
}
