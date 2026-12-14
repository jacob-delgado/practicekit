import Accessibility
import Practice
import Theory

/// The song set up for a run that tests it, a cold run or a review's: the
/// step holds the set-up for the run only (``TestSetUps``), as the player
/// showing the song closes on another screen and opens anew on coming
/// back. It is applied to every player showing the step's song, and drops
/// as the run is played, the step is left or the session ends, the
/// person's own Key and mix never written over.
extension SessionModel {
    /// Why the step's set-up drops.
    enum TestSetUpDrop {
        /// The run that tests the song was played: dropped for good.
        case runPlayed
        /// The step is no longer current: held for coming back.
        case stepLeft
    }

    /// Sets `player`'s song up for a run that tests it, `part` looped when
    /// given: full speed, all of it heard, and for the run, held by the
    /// step, Key at the band's key and the song's guitar off with the rest
    /// of the band heard. What was played before is forgotten.
    func setUpForTheTest(on player: some StepPlayer, looping part: SongFocus.Part?) {
        player.setUpForTheTest(looping: part)
        testSetUps.setUp(onStep: run.index)
        holdTheTestSetUp(on: player)
        forgetPlayed(on: player)
    }

    /// Turns the song's guitar off again for the step's run, the rest of
    /// the band heard with it, Key as the step holds it.
    func holdTheGuitarOff(on player: some StepPlayer) {
        testSetUps.holdTheGuitarOff(onStep: run.index)
        holdTheTestSetUp(on: player)
    }

    /// Once the step is on and a player shows its song: the day's cold run
    /// that can count set up, once a step, or what the step's set-up still
    /// holds, on a player opened again.
    func setUpTheTestIfDue() {
        guard let player = stepPlayer, player.songPath == stepSong?.path else { return }
        if coldRunDay != nil, stepSetUps.takeColdRun(onStep: run.index) {
            setUpForTheTest(on: player, looping: nil)
        } else {
            holdTheTestSetUp(on: player)
        }
    }

    /// Holds what the current step's set-up holds on `player`, following
    /// the controls the person changes there.
    private func holdTheTestSetUp(on player: some StepPlayer) {
        let step = run.index
        guard let setUp = testSetUps.held(onStep: step) else { return }
        let before = testSetUps.keyMove(onStep: step)
        let moved = player.hold(setUp, movedBefore: before) { [weak self] held in
            self?.testSetUps.follow(held, onStep: step)
        }
        // The player's answer stands, none included: placed again at the
        // person's own Key, nothing is left to give back.
        testSetUps.keyMoved(moved, onStep: step)
    }

    /// What the current step's set-up still holds; nil when it has none.
    var testSetUpHeld: TestSetUp? { testSetUps.held(onStep: run.index) }

    /// Key's move given back after the current step's cold run, to say
    /// so; nil when Key didn't move.
    var keyGivenBack: KeyMove? { testSetUps.keyGivenBack(onStep: run.index) }

    /// `step`'s set-up drops, as `drop` says, from the player showing its
    /// song: the person's own Key, capo and mix back, as they were before
    /// the run, the guitar still off. Gives what Key and the capo going
    /// back say, for VoiceOver to hear as it happens, on whichever step
    /// the person is; nil when neither moved.
    func dropTheTestSetUp(onStep step: Int, as drop: TestSetUpDrop) -> String? {
        if let player = stepPlayer, player.songPath == song(ofStep: step)?.path,
            let recorded = player.dropTheTestSetUp()
        {
            // The song's key named as the player reads it now, since the
            // move, which came as the player opened.
            testSetUps.keyRead(recorded, onStep: step)
        }
        let back =
            switch drop {
            case .runPlayed: testSetUps.runPlayed(onStep: step)
            case .stepLeft: testSetUps.left(step)
            }
        return back?.backSaid
    }

    /// Says `said` to VoiceOver, when there is something to say.
    static func announce(_ said: String?) {
        guard let said, !said.isEmpty else { return }
        AccessibilityNotification.Announcement(said).post()
    }
}
