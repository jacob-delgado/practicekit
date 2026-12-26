import Practice
import PracticeVocabulary

/// What VoiceOver hears as a run is marked (docs/design.md, *VoiceOver*).
extension SessionModel {
    /// What is said as `rep` is marked, in one announcement, as two in a
    /// row cut each other off: the mark and the count it leaves, by the
    /// stage it was `marked` in; then what the coach shows after it, and
    /// what the mark brings: a cold run's day, Key's return (`keyBack`),
    /// a run through's next question.
    func markSaid(
        _ rep: Rep, in marked: CoachStage, recorded: RepCoach.Recorded, keyBack: String?
    ) -> String {
        let count = coach.count(after: recorded)
        return [
            marked.markSaid(rep, count: count), lineSaid(after: count),
            recorded.wasColdRun ? coldRunMilestoneSaid : nil,
            recorded.run == .runThrough ? runThroughSaid(keyBack: keyBack) : keyBack,
        ].compactMap(\.self).joined(separator: " ")
    }

    /// What the coach shows after `count`: a pass's meaning and the tempo
    /// for next time, or the line in the count's place: the run once more
    /// a review's slip held asks for, or what clean in a row over a loop
    /// or another section are worth.
    private func lineSaid(after count: CoachStage.CountSaid) -> String? {
        switch count {
        case .passed: ladder.map { "\($0.meaning) \($0.nextTime)" } ?? Rep.passedMeans
        case .inTheLineShown: onceMoreAsked ?? heldPassageLine
        case .notCounted, .inARow: nil
        }
    }
}
