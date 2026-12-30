import Practice
import PracticeVocabulary

/// What VoiceOver hears as a run is marked (docs/design.md, *VoiceOver*).
extension SessionModel {
    /// What is said as `rep` is marked, in one announcement, as two in a
    /// row cut each other off: the mark and the count it leaves, by the
    /// stage it was `marked` in, or the scale step's `gateSaid` in their
    /// place, as its page shows the count; then what the coach shows
    /// after it, and what the mark brings: a cold run's day or what its
    /// miss is for, Key's return (`keyBack`), a run through's next
    /// question, and help that misses brought.
    func markSaid(
        _ rep: Rep, in marked: CoachStage, recorded: RepCoach.Recorded, gateSaid: String?,
        keyBack: String?
    ) -> String {
        let count = coach.count(after: recorded)
        let said =
            gateSaid.map { [$0] } ?? [marked.markSaid(rep, count: count), lineSaid(after: count)]
        return
            (said + [
                recorded.wasColdRun ? coldRunSaid(rep) : nil,
                recorded.run == .runThrough ? runThroughSaid(keyBack: keyBack) : keyBack,
                recorded.broughtHelp ? help.map { "\($0.title): things to try are below." } : nil,
            ]).compactMap(\.self).joined(separator: " ")
    }

    /// What the coach shows after `count`: a pass's meaning, the tempo
    /// for next time and what to do with the rest of the step, or the
    /// line in the count's place: what a review's run once more brings,
    /// the run once more a review's slip held asks for, or what clean in
    /// a row over a loop or another section are worth.
    private func lineSaid(after count: CoachStage.CountSaid) -> String? {
        switch count {
        case .passed:
            ladder.map { "\($0.meaning) \($0.nextTime) \(restOfStep ?? $0.restOfStep)" }
                ?? Rep.passedMeans
        case .inTheLineShown: afterOnceMore ?? onceMoreAsked ?? heldPassageLine
        case .notCounted, .inARow, .passStands: nil
        }
    }

    /// What the day's cold run, just marked `rep`, brings, as the coach
    /// shows it under the run: a clean one's day toward playing the song
    /// alone; a missed one's what a miss is for, and, where the reps
    /// follow, what it does to those days; on a step for it alone, on to
    /// the next.
    private func coldRunSaid(_ rep: Rep) -> String? {
        let alone = coachStage == .done(.coldRunAlone)
        let brought =
            rep == .clean
            ? [coldRunMilestoneSaid]
            : [FirstRunLine.missedColdRunMeans, alone ? nil : coldRunMissedLine]
        let said = (brought + [alone ? ColdRunDone.played : nil]).compactMap(\.self)
        return said.isEmpty ? nil : said.joined(separator: " ")
    }
}
