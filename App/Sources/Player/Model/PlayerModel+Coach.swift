import AudioEngine
import Foundation
import Practice
import Theory

/// What the coach's help does to the song when the person takes it (#50).
extension PlayerModel {
    /// The song's tempo at the current speed, when its tempo is known.
    var playingTempoBPM: Int? {
        song.info.tempoBPM.map { Int(($0 * speed).rounded()) }
    }

    /// Whether the guitar part alone is left out as the song plays: off for
    /// playing along, or left out in the mixer (muted, its fader down, or
    /// the others soloed), with drums, bass and vocals heard. With part of
    /// the band left out too, as with only the drums soloed, a run isn't
    /// one with the guitar off.
    var guitarIsLeftOutAlone: Bool { heardMix.leavesOut(only: .other) }

    /// Whether the song plays as a run that tests it is played: at full
    /// speed, in the band's key, its guitar left out, and all the rest
    /// heard, no register filtered out.
    var isSetUpForTheTest: Bool { isSetUpForTheTestBut(theGuitar: guitarIsLeftOutAlone) }

    /// Whether the song is set up for a run that tests it but for its
    /// guitar, heard: brought back, the run is practice.
    var isSetUpForTheTestWithTheGuitar: Bool { isSetUpForTheTestBut(theGuitar: true) }

    private func isSetUpForTheTestBut(theGuitar silent: Bool) -> Bool {
        speed == 1 && silent && isInTheBandsKey && focus == nil
    }

    /// Where Key plays the band's key on the person's guitar: the shift
    /// that makes up for the song's tuning or capo, or none.
    var bandsKey: KeyShift { songTuning.bandsKeyShift(playedIn: yourTuning, capo: yourCapo) }

    /// Whether Key plays the band's key on the person's guitar: the song's
    /// own, or moved just to make up for its tuning, which a run that
    /// tests the song can be played in.
    var isInTheBandsKey: Bool { keyShift.isTheBandsKey(matching: bandsKey) }

    /// Sets the song up for a run that tests it: full speed, in the band's
    /// key (Key left where it makes up for the song's tuning), all of it
    /// heard, its guitar off, and for one part, `part` looped as
    /// ``LoopPart`` loops it. Gives where Key was when it moved it, or the
    /// song's own key when it didn't, for the session to keep.
    @discardableResult
    func setUpForTheTest(looping part: SongFocus.Part? = nil) -> KeyShift {
        if let part { setLoop(LoopPart.loop(of: part, on: self)) }
        let before = isInTheBandsKey ? KeyShift.none : keyShift
        speed = 1
        if before != .none { keyShift = .none }
        focus = nil
        turnGuitarOffForTheBand()
        return before
    }

    /// The run that tests the song was played, or its step left: Key back
    /// at `key`, where the person had it, when given, and their own mix
    /// back with the guitar still off.
    func testEnded(keyBack key: KeyShift?) {
        if let key { keyShift = key }
        if runMix == .guitarOffForTheBand { runMix = .guitarOff }
    }

    /// Turns the guitar part off with the rest of the band heard, for
    /// this run only: no part soloed, and drums, bass and vocals unmuted
    /// and up, so a run counts as one with the guitar off
    /// (``guitarIsLeftOutAlone``). The song's saved mix stays as it is.
    func turnGuitarOffForTheBand() {
        runMix = .guitarOffForTheBand
    }

    /// What the run's mix changes of the song's own to bring the band
    /// back, said: "vocals on, no part soloed"; nil when nothing.
    var bandBroughtBack: String? {
        runMix == .guitarOffForTheBand ? mix.changesHearingEvery(but: .other) : nil
    }

    /// Whether the guitar part is heard as the song plays.
    var guitarIsHeard: Bool { heardMix.effectiveGain(of: .other) > 0 }

    /// What keeps the song from being set up for a run that tests it:
    /// Key first, as it is what a person most often moves.
    var offForTheTest: OffForTheTest {
        var off: [OffForTheTest.Setting] = []
        if !isInTheBandsKey { off.append(.key(keyShift, recorded: likelyKey)) }
        if speed != 1 {
            off.append(.speed(bpm: playingTempoBPM, fullSpeedBPM: song.info.fullSpeedBPM))
        }
        if let focus { off.append(.focus(band: focus.title)) }
        if guitarIsHeard {
            off.append(.guitarOn)
        } else if !guitarIsLeftOutAlone {
            off.append(.bandLeftOut)
        }
        return OffForTheTest(off)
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
