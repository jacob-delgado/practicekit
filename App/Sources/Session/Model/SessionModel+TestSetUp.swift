import Practice
import Theory

/// The song set up for a run that tests it, a cold run or a review's, and
/// where Key was before, given back after: the session keeps it per step
/// (``KeysBeforeTheTest``), as the player showing the song closes on
/// another screen and opens anew on coming back.
extension SessionModel {
    /// Sets `player`'s song up for a run that tests it, `part` looped when
    /// given, keeping where Key was to give back, and forgetting what was
    /// played before.
    func setUpForTheTest(on player: some StepPlayer, looping part: SongFocus.Part?) {
        let before = player.setUpForTheTest(looping: part)
        keysBeforeTheTest.setUp(from: before, onStep: run.index)
        forgetPlayed(on: player)
    }

    /// Sets the song up for the day's cold run that can count, once the
    /// step on it is on and the player shows the song: full speed, in the
    /// band's key, its guitar off. Once a step, so the guitar kept on stays
    /// on, coming back to the step.
    func setUpTheColdRunIfDue() {
        guard coldRunDay != nil, let player = stepPlayer, player.songPath == stepSong?.path,
            stepSetUps.takeColdRun(onStep: run.index)
        else { return }
        setUpForTheTest(on: player, looping: nil)
    }

    /// Where Key was before the current step's song was set up for the
    /// test, still to give back; nil when the set-up didn't move it.
    var keyBeforeTheTest: KeyShift? { keysBeforeTheTest.before(onStep: run.index) }

    /// Where Key went back to after the current step's cold run, to say
    /// so; nil when it didn't move.
    var keyGivenBack: KeyShift? { keysBeforeTheTest.givenBack(onStep: run.index) }

    /// The run that tests the song on `step` was played, or the step is
    /// left: Key goes back where the person had it, unless they moved it
    /// since, and their own mix comes back, on the player showing the
    /// step's song. With none showing, Key is kept for when one does.
    func endTheTest(onStep step: Int) {
        guard let player = stepPlayer, player.songPath == song(ofStep: step)?.path else { return }
        let key = keysBeforeTheTest.giveBack(onStep: step, keyNow: player.keyShift)
        player.testEnded(keyBack: key)
    }
}
