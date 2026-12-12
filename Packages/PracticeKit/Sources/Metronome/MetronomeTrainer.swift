/// The speed trainer's count: clean runs in a row at the tempo. It steps
/// the tempo up only for clean runs, as the practice method does, so it
/// never trains speeding past control.
public struct MetronomeTrainer: Equatable, Sendable {
    /// Clean runs in a row since the last step or miss.
    public private(set) var cleanInARow = 0

    /// A trainer with nothing counted.
    public init() {}

    /// A clean run: after `settings`' clean runs in a row, the tempo steps
    /// up by its step, up to its cap, one of the person's own tempos.
    /// Nothing while the trainer is off.
    public mutating func clean(_ settings: inout MetronomeSettings) {
        guard settings.trainerStepBPM > 0 else { return }
        cleanInARow += 1
        guard cleanInARow >= settings.trainerCleanRuns else { return }
        cleanInARow = 0
        let cap = max(settings.trainerCapBPM, settings.tempoBPM)
        settings.tempoBPM = min(settings.tempoBPM + Double(settings.trainerStepBPM), cap)
    }

    /// A run with a mistake: the tempo holds and the count starts again.
    public mutating func miss() {
        cleanInARow = 0
    }
}
