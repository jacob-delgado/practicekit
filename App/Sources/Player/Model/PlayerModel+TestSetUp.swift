import AudioEngine
import Library
import Practice
import PracticeVocabulary
import Theory

/// A session step's set-up for a run that tests the song, as the player
/// holds it for the run only (``TestSetUp``): Key at the band's key, the
/// capo moved with it, the song's guitar off and the rest of the band
/// heard, none of it saved. The session applies it to each player
/// showing the step's song and drops it (SessionModel+TestSetUp.swift); a
/// control the person changes ends its part, and the session is told.
extension PlayerModel {
    /// What it holds of a step's set-up now; all false when nothing.
    var testSetUpHeld: TestSetUp {
        var held = TestSetUp(holdsKey: keptKey != nil, holdsTheCapo: keptCapo != nil)
        if case .guitarOffForTheTest(let bandHeard) = runMix {
            held.holdsTheGuitarOff = true
            held.holdsTheBand = bandHeard
        }
        return held
    }

    /// Holds `setUp` for the step's run, telling `changed` what it holds
    /// after each change the person makes. Key goes to the band's key on
    /// the person's guitar and the capo with it (``KeyMove/forTheTest``),
    /// worked out afresh each time from the song's tuning as it is now and
    /// from the person's own Key and capo as they were before the run:
    /// kept here, or on a player opened again, the capo as the step's
    /// move found it, `before`. A capo the person set as it held stays
    /// theirs (`setUp` holds no capo), Key at the band's key with it.
    /// Gives what it moved; nil when nothing.
    func hold(
        _ setUp: TestSetUp, movedBefore before: KeyMove?,
        changed: @escaping (TestSetUp) -> Void
    ) -> KeyMove? {
        testSetUpChanged = changed
        if setUp.holdsTheGuitarOff {
            runMix = .guitarOffForTheTest(bandHeard: setUp.holdsTheBand)
        }
        if setUp.holdsKey, keptKey == nil { keptKey = keyShift }
        if setUp.holdsTheCapo, keptCapo == nil { keptCapo = before?.capo?.own ?? yourCapo }
        keyMoveForTheTest = moveForTheTest(holding: setUp, movedBefore: before)
        holdTheMove()
        return keyMoveForTheTest
    }

    /// Sets Key and the capo where the step's move holds them, or to the
    /// person's own where it moved neither.
    private func holdTheMove() {
        let move = keyMoveForTheTest
        withoutSaving {
            if let own = keptKey {
                let key = move.flatMap { $0.holdsKey ? $0.bands : nil } ?? own
                if key != keyShift { keyShift = key }
            }
            if let own = keptCapo {
                let fret = move?.capo?.held ?? own
                if fret != yourCapo { yourCapo = fret }
            }
        }
    }

    /// Where the step's set-up moves Key and the capo from the person's
    /// own: with the capo held, as ``KeyMove/forTheTest`` says; Key alone,
    /// to the band's key with the capo as it is; with Key the person's,
    /// what is still held of the capo's move.
    private func moveForTheTest(
        holding setUp: TestSetUp, movedBefore before: KeyMove?
    )
        -> KeyMove?
    {
        guard let own = keptKey else { return (keyMoveForTheTest ?? before)?.holding(setUp) }
        guard let capo = keptCapo else {
            return own.isTheBandsKey(matching: bandsKey)
                ? nil : KeyMove(own: own, bands: bandsKey, recorded: likelyKey)
        }
        return KeyMove.forTheTest(own: own, capo: capo, recorded: likelyKey) {
            bandsKey(withCapo: $0)
        }
    }

    /// Drops what it holds of a step's set-up: the person's own Key and
    /// capo back, as they were before the run, and their own mix, the
    /// guitar still off. Gives the song's key as read now, for Key's
    /// return to name.
    func dropTheTestSetUp() -> ModalScale? {
        testSetUpChanged = nil
        runMix = runMix.afterTheTest
        keyMoveForTheTest = nil
        withoutSaving {
            if let own = keptKey, own != keyShift { keyShift = own }
            if let own = keptCapo, own != yourCapo { yourCapo = own }
        }
        keptKey = nil
        keptCapo = nil
        return likelyKey
    }

    /// The person moved Key: theirs from here on, saved, and a step's hold
    /// on it ends, the capo's left as it is.
    func personMovedKey() {
        guard keptKey != nil else { return }
        keptKey = nil
        personEndedAHold()
    }

    /// The person set the capo on their guitar: theirs from here on, and a
    /// step's hold on it ends, Key's left as it is.
    func personMovedCapo() {
        guard keptCapo != nil else { return }
        keptCapo = nil
        personEndedAHold()
    }

    /// Keeps what is still held of the step's move, and tells the step.
    private func personEndedAHold() {
        keyMoveForTheTest = keyMoveForTheTest?.holding(testSetUpHeld)
        testSetUpChanged?(testSetUpHeld)
    }

    /// The mix the mixer shows: the saved one, or the band as a test hears
    /// it while a step holds it.
    var shownMix: MixSettings { runMix.shown(mix) }

    /// The person's change to `stem`'s strip in the mixer, from what it
    /// shows (``shownMix``), saved over their own strip, the control they
    /// changed alone: No guitar ends, as any change in the mixer ends it;
    /// a step's band is no longer brought back for the test, its guitar
    /// still off, and the step is told.
    func changeStrip(_ stem: Stem, to strip: StemSettings) {
        let before = testSetUpHeld
        mix = runMix.savedMix(mix, changing: stem, to: strip)
        runMix = runMix.afterAMixerChange
        if testSetUpHeld != before { testSetUpChanged?(testSetUpHeld) }
    }

    /// What the step's set-up changes of the song's own mix to bring the
    /// band back, said: "vocals on, nothing soloed"; nil when nothing.
    var bandBroughtBack: String? {
        guard runMix == .guitarOffForTheTest(bandHeard: true) else { return nil }
        return mix.changesHearingEvery(but: .other)
    }

    /// Key for a run that tests the song, where it isn't the recording's:
    /// moved from the person's own by the step, and the capo with it, the
    /// song's key and the shapes to play on the person's guitar as tuned
    /// named once read; then why the band's key needs it, and what that
    /// asks of the guitar; and the capo the step still holds once the
    /// person moved Key.
    var keyForTheTestSaid: String? {
        let moved = keyMoveForTheTest.flatMap { move -> String? in
            guard move.holdsKey else { return nil }
            var named = move.naming(theirCapoOn: yourCapo)
            if let likelyKey { named.recorded = likelyKey }
            return named.movedSaid(playedIn: yourTuning)
        }
        let why = bandsKeyReason.map { reason in
            let key =
                moved == nil
                ? "Key is \(keyShift.saidAsMoved(recorded: likelyKey)), the band's key on your "
                    + "guitar. " : ""
            return key + reason
        }
        let said = [moved, why, capoHeldForTheTestSaid].compactMap(\.self)
        return said.isEmpty ? nil : said.joined(separator: " ")
    }

    /// The capo the step still holds once the person moved Key, said with
    /// the shapes to play behind it at Key now, on their guitar as tuned,
    /// the song's key as read now (``KeyMove/capoHeldSaid(withKeyAt:playedIn:)``);
    /// nil while the step holds Key, or no capo.
    var capoHeldForTheTestSaid: String? {
        guard var move = keyMoveForTheTest else { return nil }
        if let likelyKey { move.recorded = likelyKey }
        return move.capoHeldSaid(withKeyAt: keyShift, playedIn: yourTuning)
    }

    /// Why Key sits away from the recording's key while it plays the
    /// band's key on the person's guitar, and what their guitar does
    /// there; nil when it plays the recording's key, or another.
    var bandsKeyReason: String? {
        guard keyShift == bandsKey else { return nil }
        return songTuning.bandsKeyReason(playedIn: yourTuning, capo: yourCapo)
    }
}
