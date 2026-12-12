/// The click as a session's steps tell it: the metronome, seen through
/// these three events alone, so the session can't reach the rest of its
/// controls.
@MainActor
protocol StepClick {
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
    /// The step's tempo changed within it (``clickTempo``): its scale's
    /// gate part moved on, or the click came in place of its song.
    func stepTempoChanged() {
        stepClick.sessionStepTempoChanged(to: clickTempo)
    }
}
