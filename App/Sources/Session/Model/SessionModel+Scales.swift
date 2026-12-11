import Foundation
import Journal
import Practice

/// The scale step's runs from memory, and the scale on now.
extension SessionModel {
    /// Whether the scale step waits for a run from memory, which Clean or
    /// Miss judges on its own, apart from the step's count.
    var awaitsScaleFromMemory: Bool {
        run.step.kind == .scale && stepScales?.awaitsColdRun == true
    }

    /// The scale step on now's scale: a long day's recall in its last
    /// stretch, once made, else the day's work on it.
    var stepScales: ScaleModel? {
        guard case .scaleFromMemory = run.step.step else { return scales }
        return scalesFromMemory ?? scales
    }

    /// Judges `rep` as the run from memory the scale step awaits, if it
    /// awaits one, kept apart from the reps of the scale it works on: a
    /// passed scale's, for the scale; a long day's recall, as the step's
    /// one rep. Whether it was one.
    func markFromMemory(_ rep: Rep) -> Bool {
        guard awaitsScaleFromMemory else { return false }
        guard run.canRecordRep else { return true }
        stepScales?.recordColdRun(rep)
        if case .scaleFromMemory = run.step.step { keepRecall(rep) }
        return true
    }

    /// Keeps a long day's run of its scale from memory as the step's rep,
    /// apart from its count.
    private func keepRecall(_ rep: Rep) {
        let step = record.orderedSteps[run.index]
        let (date, tempo) = (Date.now, clickTempo)
        problems.attempt(.notSaved("your run from memory")) { [journal] in
            try journal.recordRep(
                clean: rep == .clean, coldRun: false, tempoBPM: tempo, in: step, at: date)
        }
    }
}
