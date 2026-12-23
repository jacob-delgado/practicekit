import Foundation

/// A suggested plan as the person changes it before starting: minutes per
/// step, steps added, removed or moved, the total following. Approving it
/// gives the only plan a session runs.
public struct PlanDraft: Equatable, Sendable {
    /// Why an edit couldn't be made.
    public enum EditError: Error, Equatable {
        /// No step with that identity.
        case noSuchStep
        /// Minutes outside 1 to 60.
        case minutesOutOfRange
        /// A plan keeps at least one step.
        case lastStep
        /// The step isn't timed, so has no minutes to change: Tune.
        case notTimed
    }

    /// The minutes a timed step may have; Tune has none
    /// (``PracticeVocabulary/StepKind/isTimed``).
    public static let minutesPerStep = 1...60

    /// The plan as suggested.
    public let suggested: [PlannedStep]
    /// The plan now.
    public private(set) var steps: [PlannedStep]

    /// A draft of `suggested`, unchanged.
    public init(suggested: [PlannedStep]) {
        self.suggested = suggested
        steps = suggested
    }

    /// The minutes the plan adds up to.
    public var totalMinutes: Int { steps.reduce(0) { $0 + $1.minutes } }
    /// Whether the person has changed it.
    public var isEdited: Bool { steps != suggested }

    /// Gives step `id` `minutes`; the total follows. Tune has none to give.
    public mutating func setMinutes(_ minutes: Int, of id: PlannedStep.ID) throws(EditError) {
        guard let index = steps.firstIndex(where: { $0.id == id }) else { throw .noSuchStep }
        guard steps[index].kind.isTimed else { throw .notTimed }
        guard Self.minutesPerStep.contains(minutes) else { throw .minutesOutOfRange }
        steps[index].minutes = minutes
    }

    /// Adds `step` for `minutes` at the end; Tune for none, as it isn't
    /// timed.
    @discardableResult
    public mutating func add(_ step: PracticeStep, minutes: Int) throws(EditError) -> PlannedStep.ID
    {
        guard !step.kind.isTimed || Self.minutesPerStep.contains(minutes) else {
            throw .minutesOutOfRange
        }
        let planned = PlannedStep(step, minutes: step.kind.isTimed ? minutes : 0)
        steps.append(planned)
        return planned.id
    }

    /// Removes step `id`; the last can't go.
    public mutating func remove(_ id: PlannedStep.ID) throws(EditError) {
        guard let index = steps.firstIndex(where: { $0.id == id }) else { throw .noSuchStep }
        guard steps.count > 1 else { throw .lastStep }
        steps.remove(at: index)
    }

    /// Moves step `id` one place earlier (`by: -1`) or later (`by: 1`).
    public mutating func move(_ id: PlannedStep.ID, by offset: Int) throws(EditError) {
        guard let index = steps.firstIndex(where: { $0.id == id }) else { throw .noSuchStep }
        let target = min(max(index + offset, 0), steps.count - 1)
        guard target != index else { return }
        steps.insert(steps.remove(at: index), at: target)
    }

    /// Back to the plan as suggested.
    public mutating func reset() {
        steps = suggested
    }

    /// The plan to run: at least the shortest session.
    public func approve() throws(SessionPlan.Failure) -> ApprovedPlan {
        guard totalMinutes >= SessionPlan.shortest else {
            throw .tooShort(minimum: SessionPlan.shortest)
        }
        return ApprovedPlan(steps: steps)
    }
}

/// A plan the person approved: the only plan a session runs.
public struct ApprovedPlan: Equatable, Sendable {
    /// Its steps, in order.
    public let steps: [PlannedStep]

    /// Only a draft makes one.
    init(steps: [PlannedStep]) {
        self.steps = steps
    }

    /// The minutes it adds up to.
    public var totalMinutes: Int { steps.reduce(0) { $0 + $1.minutes } }
}
