import AudioEngine
import Foundation
import Practice
import PracticeVocabulary
import Theory

/// What the coach's help does to the song when the person takes it (#50).
extension PlayerModel {
    /// The song's tempo at the current speed, as the player shows it and
    /// a run keeps it, when its tempo is known.
    var playingTempoBPM: Int? { song.tempo.bpm(atSpeed: speed) }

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
    var bandsKey: KeyShift { bandsKey(withCapo: yourCapo) }

    /// Where Key plays the band's key on the person's guitar as tuned, with
    /// a capo on `fret`.
    func bandsKey(withCapo fret: Int) -> KeyShift {
        songTuning.bandsKeyShift(playedIn: yourTuning, capo: fret)
    }

    /// Whether Key plays the band's key on the person's guitar: the song's
    /// own, or moved just to make up for its tuning, which a run that
    /// tests the song can be played in.
    var isInTheBandsKey: Bool { keyShift.isTheBandsKey(matching: bandsKey) }

    /// Sets the song up for a run that tests it, as far as the song's own
    /// settings go: full speed, no register filtered out, and for one
    /// part, `part` looped as ``LoopPart`` loops it. The session's step
    /// holds the rest for the run (``hold(_:changed:)``).
    func setUpForTheTest(looping part: SongFocus.Part? = nil) {
        if let part { loop(part) }
        speed = 1
        focus = nil
    }

    /// Whether the guitar part is heard as the song plays.
    var guitarIsHeard: Bool { heardMix.effectiveGain(of: .other) > 0 }

    /// What keeps the song from being set up for a run that tests it:
    /// Key first, as it is what a person most often moves.
    var offForTheTest: OffForTheTest {
        var off: [OffForTheTest.Setting] = []
        if !isInTheBandsKey { off.append(.key(keyShift, recorded: likelyKey)) }
        if speed != 1 {
            off.append(.speed(bpm: playingTempoBPM, fullSpeedBPM: song.tempo.fullSpeedBPM))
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
        guard let speed = song.tempo.speed(ofBPM: Double(bpm)) else { return }
        let range = SongSettings.speedRange
        self.speed = min(max(speed, range.lowerBound), range.upperBound)
    }

    func apply(_ action: Suggestion.Action) {
        let tempo = song.tempo.bpm ?? 0
        switch action {
        case .slowDown(.bpm(let bpm)):
            // Offered in BPM only where the song's tempo is known.
            guard let share = song.tempo.speed(ofBPM: Double(bpm)) else { return }
            changeSpeed(by: -share)
        case .slowDown(.shareOfFullSpeed(let share)):
            changeSpeed(by: -share)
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
