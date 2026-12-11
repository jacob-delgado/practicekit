import AudioEngine
import Foundation
import Practice

/// What the coach's help does to the song when the person takes it (#50).
extension PlayerModel {
    /// The song's tempo at the current speed, when its tempo is known.
    var playingTempoBPM: Int? {
        song.info.tempoBPM.map { Int(($0 * speed).rounded()) }
    }

    /// Whether the guitar part is silent as the song plays: off for playing
    /// along, or left out in the mixer (muted, its fader down, or other
    /// parts soloed).
    var guitarIsSilent: Bool { guitarIsOff || mix.effectiveGain(of: .other) == 0 }

    /// Whether the song plays as a run that tests it is played: at full
    /// speed, in the band's key, its guitar silent, and all of it heard,
    /// no register filtered out.
    var isSetUpForTheTest: Bool { isSetUpForTheTestBut(theGuitar: guitarIsSilent) }

    /// Whether the song is set up for a run that tests it but for its
    /// guitar, heard: brought back, the run is practice.
    var isSetUpForTheTestWithTheGuitar: Bool { isSetUpForTheTestBut(theGuitar: true) }

    private func isSetUpForTheTestBut(theGuitar silent: Bool) -> Bool {
        speed == 1 && silent && keyShift == .none && focus == nil
    }

    /// Sets the song up for a run that tests it: full speed, in the band's
    /// key, all of it heard, its guitar off, and for one part, `part`
    /// looped as ``LoopPart`` loops it. Where Key was is kept, to be said.
    /// What was played before is forgotten: a few bars heard slower, with
    /// the guitar, are none of the run.
    func setUpForTheTest(looping part: SongFocus.Part? = nil) {
        if let part { setLoop(LoopPart.loop(of: part, on: self)) }
        keyBeforeTheTest = keyShift == .none ? nil : keyShift
        speed = 1
        keyShift = .none
        focus = nil
        turnGuitarOff()
        forgetPlayed()
    }

    /// Plays the song at `bpm`, within the speeds the player offers;
    /// nothing while its tempo isn't known.
    func play(atBPM bpm: Int) {
        guard let tempo = song.info.tempoBPM, tempo > 0 else { return }
        let range = SongSettings.speedRange
        speed = min(max(Double(bpm) / tempo, range.lowerBound), range.upperBound)
    }

    func apply(_ action: Suggestion.Action) {
        let tempo = song.info.tempoBPM ?? 0
        switch action {
        case .slowDown(let bpm):
            // A BPM is a share of the song's tempo; without one, a tenth.
            changeSpeed(by: tempo > 0 ? -Double(bpm) / tempo : -0.1)
        case .smallerLoop:
            setLoop(smallerLoop(barSeconds: tempo > 0 ? 60 / tempo * Double(beatsPerBar) : 2))
        }
    }

    /// Two bars around the middle of the loop, or around where the song is;
    /// half the loop when it is already that short, never under a beat.
    private func smallerLoop(barSeconds: Double) -> ClosedRange<Double> {
        let middle = loop.map { ($0.lowerBound + $0.upperBound) / 2 } ?? positionSeconds
        let current = loop.map { $0.upperBound - $0.lowerBound } ?? .infinity
        let wanted = current > barSeconds * 2 ? barSeconds * 2 : current / 2
        let half = max(wanted, barSeconds / Double(max(beatsPerBar, 1))) / 2
        let start = max(0, middle - half)
        return start...min(max(durationSeconds, start), middle + half)
    }
}
