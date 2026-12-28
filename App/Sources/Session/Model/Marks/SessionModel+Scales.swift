import Foundation
import Journal
import Practice

/// The scale step's runs from memory, and the scale on now.
extension SessionModel {
    /// The scale step on now's scale: a long day's recall in its last
    /// stretch, once made, else the day's work on it.
    var stepScales: ScaleModel? {
        guard case .scaleFromMemory = run.step.step else { return scales }
        return scalesFromMemory ?? scales
    }

    /// Judges `rep` as the run from memory the scale step awaits, if it
    /// awaits one, kept apart from the reps of the scale it works on: a
    /// passed scale's, for the scale; a long day's recall, as the step's
    /// one rep. Said to VoiceOver as it is marked, with how it went, as
    /// the step shows it, or why it couldn't be saved; then, where it
    /// leads into free play, the coach's line for that, as the marks go.
    /// Whether it was one.
    func markFromMemory(_ rep: Rep) -> Bool {
        guard coachStage == .scaleFromMemory, let scales = stepScales else { return false }
        guard run.canRecordRep(countIn: stepCountIn) else { return true }
        let result = scales.recordColdRun(rep)
        if case .scaleFromMemory = run.step.step { keepRecall(rep) }
        let said =
            result.map { $0.said(cleanToPass: scales.rules.cleanToPass) } ?? scales.problem
            ?? CoachStage.scaleFromMemory.markSaid(rep, count: .notCounted)
        let freePlay =
            coachStage == .freePlay ? CoachView.freePlayLine(onLastStep: isOnLastStep) : nil
        Self.announce([said, freePlay].compactMap(\.self).joined(separator: " "))
        return true
    }

    /// Keeps a long day's run of its scale from memory as the step's rep,
    /// apart from its count.
    private func keepRecall(_ rep: Rep) {
        let step = record.orderedSteps[run.index]
        let (date, tempo) = (Date.now, clickTempo)
        problems.attempt(.notSaved("your run from memory")) { [journal] in
            try journal.recordRep(
                clean: rep == .clean, coldRun: false,
                tempo: tempo.map { .metronome(bpm: $0) } ?? .unmeasured, in: step, at: date)
        }
    }
}
