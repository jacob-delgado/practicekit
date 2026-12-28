/// The click as a session's steps tell it: the metronome, seen through
/// these three events and whether it counts in, so the session can't
/// reach the rest of its controls.
@MainActor
protocol StepClick {
    /// Whether it is counting in a step's run: the bars a step's own
    /// start of it or a lead-in begins with (none, one or two, as its
    /// Count-in is set; a lead-in's at least one), before what it counts
    /// in is played, so no run is marked (``SessionRun/CountIn``). Never
    /// another start's, which may come just after a run: the person's
    /// own, a sound giving the click back, or a song letting it go as it
    /// pauses (``ClickStarter``).
    var isCountingIn: Bool { get }
    /// A step began, with a tempo of its own, or none: one with a tempo
    /// starts its click, even at the last one's tempo, as the person may
    /// have stopped the last one's.
    func sessionStepBegan(tempo: Int?)
    /// The step's tempo changed within it, to `tempo`: its scale's gate
    /// part moved on, or the click came in place of its song's tracks.
    func sessionStepTempoChanged(to tempo: Int?)
    /// The session ended, and its steps with it.
    func sessionEnded()
}

extension SessionModel {
    /// Does `change`, telling the click if the step's tempo
    /// (``clickTempo``) moved with it: the click came in place of the
    /// song's tracks, or went as they came back.
    func followingTheClickTempo(_ change: () -> Void) {
        let before = clickTempo
        change()
        if clickTempo != before { stepClick.sessionStepTempoChanged(to: clickTempo) }
    }

    /// Tells the click as `scales`' tempo moves while it is the step's:
    /// a part passed, by a run or the ear check, a review begun, the scale
    /// known, or another chosen.
    func clickFollows(_ scales: ScaleModel) {
        scales.clickTempoChanged = { [weak self, weak scales] in
            guard let self, let scales, run.step.kind == .scale, stepScales === scales else {
                return
            }
            stepClick.sessionStepTempoChanged(to: clickTempo)
        }
    }
}
