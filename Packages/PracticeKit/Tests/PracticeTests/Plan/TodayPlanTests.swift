import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// Today's plan as its inputs change: kept with the person's edits for
/// the same choices, refit only while as suggested and not being edited,
/// suggested afresh for new ones.
struct TodayPlanTests {
    private static let tunedAt = Date(timeIntervalSince1970: 1_800_000_000)
    private static let tuned = PlanFit(tuning: .tunedWithinTheHour, reviewLengths: [])
    private static let due = PlanFit(tuning: .due, reviewLengths: [])

    /// A plan for Song A over `minutes`.
    private static func inputs(minutes: Int = 30) -> PlanInputs {
        var focus = PracticeFocus()
        focus.choose(.whole(songA))
        return PlanInputs(
            focus: focus, minutes: minutes, sitting: .first, songToday: .notYetPlayed,
            launchTunedAt: tunedAt, rules: PracticeRules())
    }

    /// The plan suggested for `inputs`, fit to `fit`.
    private static func shown(_ inputs: PlanInputs = inputs(), fit: PlanFit = tuned) -> TodayPlan {
        TodayPlan.waiting(.chooseFirst).replanned(for: inputs, fit: fit, isEditing: false)
    }

    /// The plan suggested for the usual inputs, its first step removed.
    private static func edited() throws -> TodayPlan {
        let plan = shown()
        var draft = try #require(plan.draft)
        try draft.remove(try #require(draft.steps.first).id)
        return plan.keeping(draft)
    }

    /// What `plan` plays, step by step, and for how long; a suggestion
    /// made again has new identities for its steps.
    private static func steps(of plan: TodayPlan) -> [String] {
        plan.draft?.steps.map { "\($0.step) \($0.minutes)" } ?? []
    }

    /// What `plan` was fit to, when shown.
    private static func fit(of plan: TodayPlan) -> PlanFit? {
        guard case .shown(_, _, let fit) = plan else { return nil }
        return fit
    }

    @Test func nothingChosenWaitsSayingWhatToChoose() {
        // Act
        let plan = Self.shown().replanned(for: nil, fit: Self.tuned, isEditing: false)

        // Assert
        #expect(plan == .waiting(.chooseFirst))
        #expect(
            TodayPlan.Waiting.chooseFirst.sentence
                == "Choose what to work on and how long, and your plan appears here.")
    }

    @Test func aLengthTooShortWaitsSayingTheLeast() {
        // Act
        let plan = Self.shown(Self.inputs(minutes: 3))

        // Assert
        #expect(plan == .waiting(.tooShort(minimum: 5)))
        #expect(plan.draft == nil)
        #expect(
            TodayPlan.Waiting.tooShort(minimum: 5).sentence == "A session is at least 5 minutes.")
    }

    @Test func theSameChoicesKeepThePersonsEdits() throws {
        // Arrange
        let edited = try Self.edited()

        // Act: a refresh, a goal ticked, the same song chosen again
        let plan = edited.replanned(for: Self.inputs(), fit: Self.tuned, isEditing: false)

        // Assert
        #expect(plan == edited)
        #expect(plan.draft?.isEdited == true)
    }

    @Test func anotherChoiceSuggestsAPlanAfresh() throws {
        // Arrange
        let edited = try Self.edited()

        // Act
        let plan = edited.replanned(for: Self.inputs(minutes: 45), fit: Self.tuned, isEditing: true)

        // Assert: the edits go with the plan they were to, even in Edit Plan
        #expect(Self.steps(of: plan) == Self.steps(of: Self.shown(Self.inputs(minutes: 45))))
        #expect(plan.draft?.isEdited == false)
    }

    @Test func theHourAfterTuningPassingRefitsAPlanAsSuggested() {
        // Act
        let plan = Self.shown().replanned(for: Self.inputs(), fit: Self.due, isEditing: false)

        // Assert: it opens by tuning now
        #expect(plan.draft?.steps.first?.step == .tune)
        #expect(Self.shown().draft?.steps.first?.step != .tune)
        #expect(Self.fit(of: plan) == Self.due)
    }

    @Test func aReviewsLengthReadLateRefitsAPlanAsSuggested() {
        // Arrange
        let read = PlanFit(
            tuning: .tunedWithinTheHour, reviewLengths: [RunThroughLength(seconds: 200)])

        // Act
        let plan = Self.shown().replanned(for: Self.inputs(), fit: read, isEditing: false)

        // Assert
        #expect(Self.fit(of: plan) == read)
    }

    @Test func anEditedPlanIsntRefit() throws {
        // Arrange
        let edited = try Self.edited()

        // Act
        let plan = edited.replanned(for: Self.inputs(), fit: Self.due, isEditing: false)

        // Assert
        #expect(plan == edited)
    }

    @Test func aPlanOpenInEditPlanIsntRefitUntilItCloses() {
        // Arrange
        let shown = Self.shown()

        // Act: open
        let open = shown.replanned(for: Self.inputs(), fit: Self.due, isEditing: true)

        // Assert: kept
        #expect(open == shown)

        // Act: closed
        let closed = open.replanned(for: Self.inputs(), fit: Self.due, isEditing: false)

        // Assert: refit
        #expect(Self.fit(of: closed) == Self.due)
    }

    @Test func editsToAPlanSinceReplacedAreDropped() throws {
        // Arrange: edits made to the 30-minute plan, which 45 minutes replaced
        let edited = try #require(try Self.edited().draft)
        let replaced = Self.shown(Self.inputs(minutes: 45))

        // Act
        let plan = replaced.keeping(edited)

        // Assert
        #expect(plan == replaced)
    }

    @Test func resetGoesBackToThePlanAsSuggested() throws {
        // Arrange
        let edited = try Self.edited()

        // Act
        let plan = edited.reset()

        // Assert
        #expect(plan.draft?.isEdited == false)
        #expect(Self.steps(of: plan) == Self.steps(of: Self.shown()))
    }
}
