/// What keeps time for a session's steps, the metronome: told by the
/// session as each step begins, as a step's tempo changes within it, and
/// as the steps end. A step begins even at the tempo of the one before,
/// so its click starts again when the person stopped the last one's.
@MainActor
protocol StepTimeKeeper: AnyObject {
    /// A step began, with a tempo of its own, or none.
    func stepBegan(tempo: Int?)
    /// The step's tempo is now `tempo`, as its scale's gate part moves on
    /// or the click comes in place of its song's tracks.
    func stepTempoChanged(to tempo: Int?)
    /// The session ended, and its steps with it.
    func stepsEnded()
}

extension SessionModel {
    /// The session started on its first step.
    func firstStepBegan() {
        timeKeeper?.stepBegan(tempo: clickTempo)
    }

    /// The step's tempo changed within it (``clickTempo``): its scale's
    /// gate part moved on, or the click came in place of its song.
    func stepTempoChanged() {
        timeKeeper?.stepTempoChanged(to: clickTempo)
    }
}
