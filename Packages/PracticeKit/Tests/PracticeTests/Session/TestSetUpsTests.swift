import Practice
import Testing
import Theory

extension KeyMove {
    /// Key moved from `own` to the recording's key, on a guitar without a
    /// capo.
    fileprivate static func from(_ own: KeyShift) -> KeyMove { KeyMove(own: own, bands: .none) }
}

/// Each step's set-up for a run that tests its song, held by the session
/// for the run only, the person's changes followed.
struct TestSetUpsTests {
    /// Key moved down from up 1 fret, and the capo on fret 1 taken off to
    /// keep the shapes.
    private static let capoOff = KeyMove(
        own: .up(1), bands: .none, capo: .moved(from: 1, to: 0))

    @Test func aSetUpHoldsAllOfItForTheStep() {
        // Arrange
        var setUps = TestSetUps()

        // Act
        setUps.setUp(onStep: 2)

        // Assert
        #expect(setUps.held(onStep: 2) == .whole)
        #expect(setUps.held(onStep: 3) == nil)
    }

    @Test func settingUpAgainLeavesACapoThePersonSetTheirs() {
        // Arrange: the person set the capo, moved Key and brought the
        // guitar back as the set-up held
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.follow(TestSetUp(), onStep: 2)

        // Act
        setUps.setUp(onStep: 2)

        // Assert: all of it held again but the capo
        #expect(
            setUps.held(onStep: 2)
                == TestSetUp(holdsKey: true, holdsTheGuitarOff: true, holdsTheBand: true))
    }

    @Test func settingUpAgainHoldsTheCapoStillHeld() {
        // Arrange: the person moved Key and brought the guitar back
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.follow(TestSetUp(holdsTheCapo: true), onStep: 2)

        // Act
        setUps.setUp(onStep: 2)

        // Assert
        #expect(setUps.held(onStep: 2) == .whole)
    }

    @Test func leavingTheStepHoldsItForComingBackAndGivesBackKey() {
        // Arrange: Key moved from up 1 fret on the step's player
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.keyMoved(.from(.up(1)), onStep: 2)

        // Act
        let back = setUps.left(2)

        // Assert: Key back to say; the set-up held for coming back, with
        // no Key back to say under a run not played
        #expect(back == .from(.up(1)))
        #expect(setUps.held(onStep: 2) == .whole)
        #expect(setUps.keyGivenBack(onStep: 2) == nil)
    }

    @Test func playingTheRunDropsTheSetUpForGoodAndSaysKeyBackUnderIt() {
        // Arrange
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.keyMoved(.from(.down(2)), onStep: 2)

        // Act
        let back = setUps.runPlayed(onStep: 2)

        // Assert
        #expect(back == .from(.down(2)))
        #expect(setUps.held(onStep: 2) == nil)
        #expect(setUps.keyGivenBack(onStep: 2) == .from(.down(2)))
    }

    @Test func aRepAfterTheRunKeepsKeysReturnToSayUntilTheStepEnds() {
        // Arrange: the run played, Key given back
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.keyMoved(.from(.up(1)), onStep: 2)
        _ = setUps.runPlayed(onStep: 2)

        // Act: a rep after it
        let back = setUps.runPlayed(onStep: 2)

        // Assert
        #expect(back == nil)
        #expect(setUps.keyGivenBack(onStep: 2) == .from(.up(1)))
    }

    @Test func aKeyThePersonSetHasNothingToGiveBack() {
        // Arrange
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.keyMoved(.from(.up(1)), onStep: 2)

        // Act: the person moved Key, which ends the hold on it
        setUps.follow(TestSetUp(holdsTheGuitarOff: true, holdsTheBand: true), onStep: 2)

        // Assert
        #expect(setUps.held(onStep: 2)?.holdsKey == false)
        #expect(setUps.runPlayed(onStep: 2) == nil)
    }

    @Test func thePersonsChangeStaysOnComingBack() {
        // Arrange
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)

        // Act: the band's part ended by a change in the mixer, then left
        setUps.follow(TestSetUp(holdsKey: true, holdsTheGuitarOff: true), onStep: 2)
        _ = setUps.left(2)

        // Assert
        #expect(setUps.held(onStep: 2) == TestSetUp(holdsKey: true, holdsTheGuitarOff: true))
    }

    @Test func aChangeOnAStepWithNoSetUpHoldsNothing() {
        // Arrange
        var setUps = TestSetUps()

        // Act
        setUps.follow(TestSetUp(holdsTheGuitarOff: true), onStep: 2)
        setUps.keyMoved(.from(.up(1)), onStep: 2)

        // Assert
        #expect(setUps.held(onStep: 2) == nil)
        #expect(setUps.left(2) == nil)
    }

    @Test func theGuitarTurnedOffAgainBringsTheBandWithItAndLeavesKey() {
        // Arrange: the guitar brought back, Key and the capo still held
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.follow(TestSetUp(holdsKey: true, holdsTheCapo: true), onStep: 2)

        // Act
        setUps.holdTheGuitarOff(onStep: 2)

        // Assert
        #expect(setUps.held(onStep: 2) == .whole)
    }

    @Test func aCapoThePersonMovedLeavesKeyAloneToGiveBack() {
        // Arrange: Key and the capo moved for the run
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.keyMoved(Self.capoOff, onStep: 2)

        // Act: the person moved the capo, which ends the hold on it alone
        setUps.follow(
            TestSetUp(holdsKey: true, holdsTheGuitarOff: true, holdsTheBand: true), onStep: 2)

        // Assert
        #expect(setUps.runPlayed(onStep: 2)?.backSaid == "Key is back up 1 fret, as you had it.")
    }

    @Test func aKeyThePersonMovedLeavesTheCapoToGiveBack() {
        // Arrange: Key and the capo moved for the run
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.keyMoved(Self.capoOff, onStep: 2)

        // Act: the person moved Key, which ends the hold on it alone
        setUps.follow(
            TestSetUp(holdsTheCapo: true, holdsTheGuitarOff: true, holdsTheBand: true), onStep: 2)

        // Assert
        #expect(setUps.runPlayed(onStep: 2)?.backSaid == "Put your capo back on fret 1.")
    }

    @Test func aPlayerThatMovesNothingLeavesNothingToGiveBack() {
        // Arrange: Key moved as the step began
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.keyMoved(.from(.up(3)), onStep: 2)

        // Act: placed again where the person's own Key is the band's
        setUps.keyMoved(nil, onStep: 2)

        // Assert
        #expect(setUps.runPlayed(onStep: 2) == nil)
    }

    @Test func theMoveHeldIsGivenToAPlayerOpenedAgain() {
        // Arrange
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)

        // Act
        setUps.keyMoved(Self.capoOff, onStep: 2)

        // Assert: the person's own Key and capo from before the run
        #expect(setUps.keyMove(onStep: 2) == Self.capoOff)
        #expect(setUps.keyMove(onStep: 3) == nil)
    }

    @Test func theKeyReadAsTheSetUpDropsNamesItAndChangesNothingElse() throws {
        // Arrange: Key and the capo moved before the song's key was read
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.keyMoved(Self.capoOff, onStep: 2)
        let aMinor = ModalScale(home: try #require(PitchClass(name: "A")), mode: .aeolian)

        // Act
        setUps.keyRead(aMinor, onStep: 2)

        // Assert
        var named = Self.capoOff
        named.recorded = aMinor
        #expect(setUps.runPlayed(onStep: 2) == named)
    }

    @Test func eachStepHoldsItsOwn() {
        // Arrange
        var setUps = TestSetUps()
        setUps.setUp(onStep: 2)
        setUps.keyMoved(.from(.up(1)), onStep: 2)

        // Act
        let other = setUps.runPlayed(onStep: 4)

        // Assert
        #expect(other == nil)
        #expect(setUps.held(onStep: 2) == .whole)
        #expect(setUps.left(2) == .from(.up(1)))
    }
}

/// Where a run that tests the song holds Key and the capo, from the
/// person's own: the capo moved with Key where that keeps their shapes.
struct KeyMoveForTheTestTests {
    /// A song in standard tuning, played without a capo: the band's key on
    /// any guitar is the recording's.
    private static func standard(_: Int) -> KeyShift { .none }

    /// A song the band tuned down a half step: on a standard guitar with
    /// no capo, Key up 1 fret plays its shapes; a capo of one's own plays
    /// the recording's key.
    private static func halfStepDown(_ capo: Int) -> KeyShift { capo == 0 ? .up(1) : .none }

    @Test(arguments: [
        (KeyShift.up(1), 1, CapoMove.moved(from: 1, to: 0)),
        (.up(1), 3, .moved(from: 3, to: 2)),
        (.down(2), 1, .moved(from: 1, to: 3)),
    ])
    func theCapoKnownMovesWithKeyToKeepTheShapes(own: KeyShift, capo: Int, moved: CapoMove) {
        // Act
        let move = KeyMove.forTheTest(own: own, capo: capo, bandsKey: Self.standard)

        // Assert
        #expect(move == KeyMove(own: own, bands: .none, capo: moved))
    }

    /// Key's frets would put the capo below the nut, or past the last
    /// fret a capo goes: the fret an octave away keeps the shapes.
    @Test(arguments: [
        (KeyShift.up(7), 2, CapoMove.moved(from: 2, to: 7)),
        (.down(3), 10, .moved(from: 10, to: 1)),
        (.down(2), 10, .moved(from: 10, to: 0)),
    ])
    func theCapoKnownMovesAnOctaveWhereKeysFretIsOffTheNeck(
        own: KeyShift, capo: Int, moved: CapoMove
    ) {
        // Act
        let move = KeyMove.forTheTest(own: own, capo: capo, bandsKey: Self.standard)

        // Assert
        #expect(move == KeyMove(own: own, bands: .none, capo: moved))
    }

    @Test func noCapoKnownLeavesItToThePerson() {
        // Act
        let move = KeyMove.forTheTest(own: .up(1), capo: 0, bandsKey: Self.standard)

        // Assert
        #expect(move == KeyMove(own: .up(1), bands: .none, capo: .unknown))
    }

    @Test func anOctaveLeavesTheCapo() {
        // Act
        let move = KeyMove.forTheTest(own: .up(12), capo: 2, bandsKey: Self.standard)

        // Assert
        #expect(move == KeyMove(own: .up(12), bands: .none))
    }

    @Test(arguments: [(KeyShift.none, 2), (.up(1), 0)])
    func keyInTheBandsKeyAlreadyMovesNothing(own: KeyShift, capo: Int) {
        // Act: the recording's key, or the band's shapes on a standard
        // guitar
        let move = KeyMove.forTheTest(own: own, capo: capo, bandsKey: Self.halfStepDown)

        // Assert
        #expect(move == nil)
    }

    @Test func keyGoesToTheBandsKeyOnTheGuitarWithTheCapoKnown() {
        // Act: up 3 frets with no capo, on a song tuned down
        let move = KeyMove.forTheTest(own: .up(3), capo: 0, bandsKey: Self.halfStepDown)

        // Assert
        #expect(move == KeyMove(own: .up(3), bands: .up(1), capo: .unknown))
    }

    /// No move asks for a capo past fret 7, where it cramps the frets
    /// too much to help, or past the person's own where that is higher:
    /// where only a fret that high keeps the shapes, the capo comes off,
    /// and Key goes to the band's key without one.
    @Test(arguments: [
        (KeyShift.up(3), 1, KeyMove(own: .up(3), bands: .none, capo: .off(from: 1))),
        (.down(3), 5, KeyMove(own: .down(3), bands: .none, capo: .off(from: 5))),
        (.down(1), 9, KeyMove(own: .down(1), bands: .none, capo: .off(from: 9))),
    ])
    func aCapoNeverMovesPastTheSeventhFret(own: KeyShift, capo: Int, moved: KeyMove) {
        // Act: capo 1 up 3 frets, whose shapes only fret 10 keeps; capo 5
        // down 3, only fret 8; capo 9 down 1, only fret 10
        let move = KeyMove.forTheTest(own: own, capo: capo, bandsKey: Self.standard)

        // Assert
        #expect(move == moved)
    }

    /// A capo the person has on past fret 7 moves within its own height:
    /// they play up there already.
    @Test func aCapoAboveTheSeventhFretMovesNoHigherThanItsOwn() {
        // Act: capo 9, Key up 1, whose shapes fret 8 keeps
        let move = KeyMove.forTheTest(own: .up(1), capo: 9, bandsKey: Self.standard)

        // Assert
        #expect(move == KeyMove(own: .up(1), bands: .none, capo: .moved(from: 9, to: 8)))
    }

    @Test func aCapoNeverMovesPastTheSeventhFretOnASongTunedDown() {
        // Act: up 2 frets with capo 1, on a song tuned down: the shapes
        // would need the capo below the nut, or an octave up at fret 11
        let move = KeyMove.forTheTest(own: .up(2), capo: 1, bandsKey: Self.halfStepDown)

        // Assert: off, Key at the band's key without a capo
        #expect(move == KeyMove(own: .up(2), bands: .up(1), capo: .off(from: 1)))
    }

    @Test func aCapoThatWouldMoveTheBandsKeyComesOff() {
        // Arrange: a song tuned down and played on the band's capo 2: up 1
        // fret plays its shapes with capo 2, down 1 fret with none, the
        // recording's key with a capo of one's own
        let bandsCapo: (Int) -> KeyShift = { [0: .down(1), 2: .up(1)][$0] ?? .none }

        // Act: up 2 frets on capo 2, whose shapes capo 1 would keep at
        // a key that is no longer the band's
        let move = KeyMove.forTheTest(own: .up(2), capo: 2, bandsKey: bandsCapo)

        // Assert
        #expect(move == KeyMove(own: .up(2), bands: .down(1), capo: .off(from: 2)))
    }

    @Test func aCapoOffWhereKeyIsTheBandsWithoutOneGoesToTheRecordings() {
        // Arrange: a song tuned down a whole step and played on the band's
        // capo 1: up 3 frets plays its shapes there, up 2 with no capo
        let bandsCapo: (Int) -> KeyShift = { [0: .up(2), 1: .up(3)][$0] ?? .none }

        // Act: up 2 frets on capo 1, whose shapes capo 2 would keep at a
        // key that is no longer the band's
        let move = KeyMove.forTheTest(own: .up(2), capo: 1, bandsKey: bandsCapo)

        // Assert: Key moved, as the set-up says it is
        #expect(move == KeyMove(own: .up(2), bands: .none, capo: .off(from: 1)))
    }

    @Test func theRecordedKeyNamesTheMove() throws {
        // Arrange
        let aMinor = ModalScale(home: try #require(PitchClass(name: "A")), mode: .aeolian)

        // Act
        let move = KeyMove.forTheTest(
            own: .up(1), capo: 0, recorded: aMinor, bandsKey: Self.standard)

        // Assert
        #expect(move?.recorded == aMinor)
    }
}

/// What the coach says of Key moved for the test, and given back.
struct KeyMoveWordsTests {
    /// A minor, as the recording's key.
    private static var aMinor: ModalScale {
        get throws { ModalScale(home: try #require(PitchClass(name: "A")), mode: .aeolian) }
    }

    @Test func keyMovedToTheRecordingIsSaidInFretsWithTheKeys() throws {
        // Arrange: up 2 frets, asking nothing of the capo
        let move = KeyMove(own: .up(2), bands: .none, recorded: try Self.aMinor)

        // Act
        let said = move.movedSaid(playedIn: .standard)

        // Assert
        #expect(
            said
                == "Key was up 2 frets (B minor): the band plays in its own key, A minor, for "
                + "this run.")
    }

    @Test func keyMovedToTheBandsKeyOnYourGuitarSaysBoth() throws {
        // Arrange: an E♭-standard song on a standard guitar, Key up 3 frets,
        // set to up 1 fret
        let move = KeyMove(own: .up(3), bands: .up(1), recorded: try Self.aMinor)

        // Act
        let said = move.movedSaid(playedIn: .standard)

        // Assert
        #expect(
            said
                == "Key was up 3 frets (C minor): for this run it's up 1 fret (B♭ minor), "
                + "the band's key on your guitar.")
    }

    @Test(arguments: [
        (CapoMove.moved(from: 1, to: 0), " Take your capo off and play Am shapes."),
        (.moved(from: 3, to: 2), " Move your capo to fret 2 and play Gm shapes."),
        (.off(from: 1), " Take your capo off and play Am shapes."),
    ])
    func theCapoKnownIsAskedToMoveWithTheShapesToPlay(capo: CapoMove, asked: String) throws {
        // Arrange
        let move = KeyMove(own: .up(1), bands: .none, recorded: try Self.aMinor, capo: capo)

        // Act
        let said = move.movedSaid(playedIn: .standard)

        // Assert
        #expect(said.hasSuffix("for this run." + asked))
    }

    /// Where the move holds no capo, the shapes behind the person's own as
    /// the player knows it: one they set as Key was held, or none, as on a
    /// player opened again, which knows no capo.
    @Test(arguments: [
        (1, " Play G♯m shapes with your capo on fret 1."),
        (0, " Play Am shapes with no capo."),
    ])
    func aMoveHoldingNoCapoNamesTheShapesBehindTheirs(fret: Int, asked: String) throws {
        // Arrange
        let move = KeyMove(own: .up(2), bands: .none, recorded: try Self.aMinor)

        // Act
        let said = move.naming(theirCapoOn: fret).movedSaid(playedIn: .standard)

        // Assert
        #expect(said.hasSuffix("for this run." + asked))
    }

    @Test func anOctaveNamesNoCapoOfTheirs() throws {
        // Arrange
        let move = KeyMove(own: .up(12), bands: .none, recorded: try Self.aMinor)

        // Act
        let named = move.naming(theirCapoOn: 1)

        // Assert
        #expect(named == move)
    }

    @Test func noCapoKnownNamesTheShapesToPlayWithoutOne() throws {
        // Arrange
        let move = KeyMove(own: .up(2), bands: .none, recorded: try Self.aMinor, capo: .unknown)

        // Act
        let said = move.movedSaid(playedIn: .standard)

        // Assert: right whatever capo the person has on
        #expect(
            said
                == "Key was up 2 frets (B minor): the band plays in its own key, A minor, for "
                + "this run. Play Am shapes with no capo.")
    }

    @Test(arguments: [
        (CapoMove.unknown, "Play B♭m shapes with no capo."),
        (.off(from: 1), "Take your capo off and play B♭m shapes."),
        (.moved(from: 4, to: 3), "Move your capo to fret 3 and play Gm shapes."),
    ])
    func theShapesNamedAreForTheGuitarAsTuned(capo: CapoMove, asked: String) throws {
        // Arrange: a guitar tuned a half step down, whose shapes sound a
        // fret lower
        let move = KeyMove(own: .up(1), bands: .none, recorded: try Self.aMinor, capo: capo)

        // Act
        let said = move.movedSaid(playedIn: .halfStepDown)

        // Assert
        #expect(said.hasSuffix("for this run. " + asked))
    }

    /// A move that keeps the person's shapes says so; one that takes the
    /// capo off as only a fret too high keeps them says so.
    @Test(arguments: [
        (CapoMove.unknown, ""),
        (.moved(from: 1, to: 0), " Take your capo off and play the same shapes."),
        (.moved(from: 3, to: 2), " Move your capo to fret 2 and play the same shapes."),
        (.off(from: 1), " Take your capo off: your shapes would need it too high up the neck."),
    ])
    func theSongsKeyUnknownAsksOnlyTheCapoMoveKnown(capo: CapoMove, asked: String) {
        // Arrange: no shapes to name until the song's key is read
        let move = KeyMove(own: .up(1), bands: .none, capo: capo)

        // Act
        let said = move.movedSaid(playedIn: .standard)

        // Assert
        #expect(said == "Key was up 1 fret: the band plays in its own key for this run." + asked)
    }

    /// Key moved by the person as the step held it: the capo the step
    /// still holds is said as it is, not as a rule, until the run gives
    /// it back.
    @Test(arguments: [
        (CapoMove.moved(from: 1, to: 0), "Your capo is still off for this run."),
        (.moved(from: 3, to: 2), "Your capo is still on fret 2 for this run."),
        (.off(from: 1), "Your capo is still off for this run."),
    ])
    func theCapoStillHeldOnceKeyIsThePersonsIsSaid(capo: CapoMove, said: String) {
        // Arrange: the song's key not read
        let move = KeyMove(own: .up(1), bands: .none, capo: capo, holdsKey: false)

        // Act & Assert
        #expect(move.capoHeldSaid(withKeyAt: .up(1), playedIn: .standard) == said)
    }

    /// An A minor song the person plays up 1 fret behind capo 1, Am
    /// shapes: the run took the capo off, then they moved Key back up, so
    /// behind the capo still held they play B♭m shapes, not the Am shapes
    /// they practiced. The shapes are a guitar's as tuned: a half step
    /// down, a fret higher.
    @Test(arguments: [
        (
            CapoMove.moved(from: 1, to: 0), KeyShift.up(1), GuitarTuning.standard,
            "Your capo is still off for this run, so play B♭m shapes."
        ),
        (
            .moved(from: 3, to: 2), .up(2), .standard,
            "Your capo is still on fret 2 for this run, so play Am shapes."
        ),
        (
            .moved(from: 1, to: 0), .up(1), .halfStepDown,
            "Your capo is still off for this run, so play Bm shapes."
        ),
    ])
    func theCapoStillHeldNamesTheShapesAtKeyOnceTheSongsKeyIsRead(
        capo: CapoMove, key: KeyShift, tuning: GuitarTuning, said: String
    ) throws {
        // Arrange
        let move = KeyMove(
            own: .up(1), bands: .none, recorded: try Self.aMinor, capo: capo, holdsKey: false)

        // Act
        let held = move.capoHeldSaid(withKeyAt: key, playedIn: tuning)

        // Assert
        #expect(held == said)
    }

    @Test(arguments: [
        KeyMove(own: .up(1), bands: .none, capo: .moved(from: 1, to: 0)),
        KeyMove(own: .up(1), bands: .none, capo: .unknown, holdsKey: false),
    ])
    func theCapoAloneIsntSaidWhileKeyIsHeldOrWithNoneKnown(move: KeyMove) {
        // Act & Assert: Key's line says the capo while Key is held
        #expect(move.capoHeldSaid(withKeyAt: .up(1), playedIn: .standard) == nil)
    }

    @Test func anOctaveAsksNothingOfTheGuitar() throws {
        // Arrange
        let move = KeyMove(own: .up(12), bands: .none, recorded: try Self.aMinor)

        // Act
        let said = move.movedSaid(playedIn: .standard)

        // Assert
        #expect(
            said == "Key was an octave up: the band plays in its own key, A minor, for this run.")
    }

    @Test(arguments: [CapoMove.moved(from: 1, to: 0), .off(from: 1)])
    func keyGivenBackAsksForTheCapoTheMoveTookOff(capo: CapoMove) throws {
        // Arrange
        let move = KeyMove(own: .up(1), bands: .none, recorded: try Self.aMinor, capo: capo)

        // Act
        let said = move.backSaid

        // Assert
        #expect(
            said == "Key is back up 1 fret (B♭ minor), as you had it: put your capo back on fret 1."
        )
    }

    @Test func keyGivenBackOnACapoMovesItBack() {
        // Arrange
        let move = KeyMove(own: .up(1), bands: .none, capo: .moved(from: 2, to: 1))

        // Act
        let said = move.backSaid

        // Assert
        #expect(said == "Key is back up 1 fret, as you had it: move your capo back to fret 2.")
    }

    @Test func keyGivenBackWithNoCapoKnownAsksForOneTakenOff() {
        // Arrange
        let move = KeyMove(own: .down(2), bands: .none, capo: .unknown)

        // Act
        let said = move.backSaid

        // Assert
        #expect(
            said
                == "Key is back down 2 frets, as you had it: if you took your capo off for the "
                + "run, put it back on.")
    }

    @Test func keyGivenBackAsksNothingOfTheGuitarTheMoveAskedNothingOf() throws {
        // Arrange
        let move = KeyMove(own: .up(3), bands: .up(1), recorded: try Self.aMinor)

        // Act
        let said = move.backSaid

        // Assert
        #expect(said == "Key is back up 3 frets (C minor), as you had it.")
    }

    @Test(arguments: [
        (CapoMove.moved(from: 2, to: 1), "Move your capo back to fret 2."),
        (.unknown, "If you took your capo off for the run, put it back on."),
    ])
    func theCapoAloneGivenBackSaysOnlyTheCapo(capo: CapoMove, said expected: String) {
        // Arrange: Key the person's own since the move
        let move = KeyMove(own: .up(1), bands: .none, capo: capo, holdsKey: false)

        // Act
        let said = move.backSaid

        // Assert
        #expect(said == expected)
    }
}
