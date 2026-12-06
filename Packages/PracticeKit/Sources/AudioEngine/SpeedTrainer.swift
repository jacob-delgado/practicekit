/// Practices a loop slowly first and speeds it up a step after each clean
/// pass, until it reaches the target speed.
public struct SpeedTrainer: Equatable, Sendable {
    /// Why trainer settings were refused.
    public enum Failure: Error, Equatable {
        /// The start must be slower than the target.
        case startNotBelowTarget
        /// The step must be a positive change in speed.
        case stepNotPositive
        /// Speeds must be within what the player can do.
        case speedOutOfRange
        /// At least one pass is needed per step.
        case passesNotPositive
    }

    /// Where the trainer is.
    public enum State: Equatable, Sendable {
        /// Practicing; counts the passes completed at the current speed.
        case training(passesAtThisSpeed: Int)
        /// At the target speed; further passes change nothing.
        case reachedTarget
    }

    /// The slowest and fastest speeds the player supports.
    public static let speedRange = PracticeRenderer.speedRange

    /// The speed to play at now.
    public private(set) var speed: Double
    /// Where the trainer is.
    public private(set) var state = State.training(passesAtThisSpeed: 0)

    private let target: Double
    private let step: Double
    private let passesPerStep: Int

    /// A trainer from `start` up to `target` in steps of `step`, moving up after
    /// every `passesPerStep` passes.
    public init(
        start: Double, target: Double, step: Double, passesPerStep: Int = 1
    )
        throws(Failure)
    {
        guard Self.speedRange.contains(start), Self.speedRange.contains(target) else {
            throw .speedOutOfRange
        }
        guard start < target else { throw .startNotBelowTarget }
        guard step > 0 else { throw .stepNotPositive }
        guard passesPerStep > 0 else { throw .passesNotPositive }
        speed = start
        self.target = target
        self.step = step
        self.passesPerStep = passesPerStep
    }

    /// Records a completed pass of the loop, raising the speed when enough
    /// passes have been made at this one.
    public mutating func passCompleted() {
        guard case .training(let passes) = state else { return }
        guard passes + 1 >= passesPerStep else {
            state = .training(passesAtThisSpeed: passes + 1)
            return
        }
        speed = min(speed + step, target)
        state = speed >= target ? .reachedTarget : .training(passesAtThisSpeed: 0)
    }
}
