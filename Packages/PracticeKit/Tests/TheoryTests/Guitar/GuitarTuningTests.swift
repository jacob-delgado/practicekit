import Testing
import Theory

struct GuitarTuningTests {
    @Test(arguments: [
        (GuitarTuning.standard, "E A D G B E"), (.halfStepDown, "E♭ A♭ D♭ G♭ B♭ E♭"),
        (.wholeStepDown, "D G C F A D"), (.dropD, "D A D G B E"), (.openG, "D G D G B D"),
        (.dadgad, "D A D G A D"), (.dropCSharp, "D♭ A♭ D♭ G♭ B♭ E♭"),
        (.bStandard, "B E A D F♯ B"), (.openE, "E B E G♯ B E"), (.openA, "E A E A C♯ E"),
        (.openC, "C G C G C E"),
    ])
    func eachTuningNamesItsStringsLowFirst(tuning: GuitarTuning, names: String) {
        // Act & Assert
        #expect(tuning.stringNames.joined(separator: " ") == names)
    }

    /// Drop C♯ is E♭ standard with its low string dropped, so the two
    /// spell their strings alike.
    @Test func eFlatStandardAndDropCSharpAreWrittenInFlats() {
        // Act
        let inFlats = GuitarTuning.allCases.filter(\.isWrittenInFlats)

        // Assert
        #expect(inFlats == [.halfStepDown, .dropCSharp])
    }

    /// Drop D keeps standard's high e, as chord boxes and tab write it.
    @Test(arguments: [
        (GuitarTuning.standard, "E A D G B e"), (.halfStepDown, "E♭ A♭ D♭ G♭ B♭ e♭"),
        (.dadgad, "D A D G A d"), (.dropC, "C G C F A D"), (.dropD, "D A D G B e"),
    ])
    func tabLowercasesTheTopStringWhenALowerOneSharesItsNameOrItIsE(
        tuning: GuitarTuning, names: String
    ) {
        // Act & Assert
        #expect(tuning.tabNames.joined(separator: " ") == names)
    }

    /// A chord shape on the strings above the lowest sounds that far from
    /// its name; an open tuning's shapes are its own.
    @Test(arguments: [
        (GuitarTuning.standard, 0), (.halfStepDown, -1), (.wholeStepDown, -2),
        (.cSharpStandard, -3), (.bStandard, -5), (.dropD, 0), (.dropCSharp, -1), (.dropC, -2),
    ])
    func chordShapesSoundAsFarAsTheUpperStringsAreTuned(tuning: GuitarTuning, offset: Int) {
        // Act & Assert
        #expect(tuning.shapesOffset == offset)
    }

    @Test func anOpenTuningsShapesAreItsOwn() {
        // Act
        let own = GuitarTuning.allCases.filter { $0.shapesOffset == nil }

        // Assert
        #expect(own == [.openG, .openD, .openE, .openA, .openC, .dadgad])
    }

    @Test func aTabsStringsGiveItsShapesOffset() {
        // Act & Assert: E♭ standard's strings, and a four-string bass's
        #expect(GuitarTuning.shapesOffset(ofStrings: [39, 44, 49, 54, 58, 63]) == -1)
        #expect(GuitarTuning.shapesOffset(ofStrings: [28, 33, 38, 43]) == nil)
    }

    @Test func onlyTuningsThatMoveEveryStringTogetherCanBeMatchedByShifting() {
        // Act
        let shiftable = GuitarTuning.allCases.filter { $0.offsetFromStandard != nil }

        // Assert
        #expect(
            shiftable == [.standard, .halfStepDown, .wholeStepDown, .cSharpStandard, .bStandard])
    }

    @Test(arguments: [
        (10, false, 3, 7), (0, false, 0, 0), (3, false, 1, 2), (5, true, 1, 4), (11, false, 4, 7),
        (9, true, 0, 9), (9, false, 0, 9), (4, false, 0, 4), (2, true, 5, 9), (3, true, 6, 9),
    ])
    func theEasiestCapoGivesOpenShapes(tonic: Int, minor: Bool, fret: Int, shapes: Int) throws {
        // Act
        let advice = try #require(Capo.easiest(tonic: PitchClass(tonic), isMinor: minor))

        // Assert: B♭ is G shapes at capo 3, C needs none, E♭ is D at 1,
        // F minor is Em at 1, B is G at 4, A minor, A and E need none; D
        // minor, whose Gm and B♭ are barres, is Am at 5, E♭ minor Am at 6
        #expect(advice.fret == fret)
        #expect(advice.shapes.value == shapes)
    }

    /// The capo for a key as chosen or shown: a mode played as the major
    /// or minor of its home, moved by Key, on a guitar whose shapes sound
    /// lower when it is tuned down.
    @Test(arguments: [
        (
            ModalScale(home: PitchClass(10), mode: .ionian), KeyShift.none, GuitarTuning.standard,
            3, "G"
        ),
        (ModalScale(home: PitchClass(9), mode: .aeolian), KeyShift.up(1), .standard, 1, "Am"),
        (ModalScale(home: PitchClass(7), mode: .mixolydian), KeyShift.none, .standard, 0, "G"),
        (ModalScale(home: PitchClass(2), mode: .dorian), KeyShift.none, .standard, 5, "Am"),
        (ModalScale(home: PitchClass(3), mode: .ionian), KeyShift.none, .halfStepDown, 0, "E"),
    ])
    func theEasiestCapoFollowsTheKey(
        key: ModalScale, shift: KeyShift, tuning: GuitarTuning, fret: Int, shapes: String
    ) throws {
        // Act
        let advice = try #require(Capo.easiest(for: key, movedBy: shift, in: tuning))

        // Assert: B♭ major is G shapes at capo 3; A minor up a fret, Am at
        // 1; G Mixolydian needs none, and D Dorian is Am shapes at 5; E♭
        // on a guitar a half step down plays E shapes
        #expect(advice.fret == fret)
        #expect(advice.shapes == shapes)
    }

    /// The capo to move to from the person's, no capo among the frets
    /// weighed: the easiest of the moves whose shapes rank easier than
    /// the ones the person's capo gives, on, off or along the neck alike.
    @Test(arguments: [
        (7, false, 2, 0, 7), (10, false, 1, 3, 7), (4, true, 3, 0, 4), (2, false, 2, 0, 2),
        (4, true, 7, 0, 4), (7, false, 7, 0, 7), (9, false, 5, 0, 9), (2, true, 0, 5, 9),
        (0, false, 10, 5, 7), (9, false, 7, 2, 7), (4, false, 4, 2, 2),
    ])
    func aCapoEasierThanThePersonsIsOffered(
        tonic: Int, minor: Bool, current: Int, fret: Int, shapes: Int
    ) throws {
        // Act
        let advice = try #require(
            Capo.easier(than: current, tonic: PitchClass(tonic), isMinor: minor))

        // Assert: G behind capo 2 plays barre F shapes, easier with none;
        // B♭ behind capo 1 plays A shapes, easier as G at 3; E minor
        // behind capo 3 plays barre C♯m shapes, easier with none; D behind
        // capo 2 plays C shapes, easier as D; E minor behind capo 7 plays
        // Am shapes and G behind capo 7 C shapes, easier as their own; A
        // behind capo 5 plays E shapes, easier as A; D minor with none
        // plays barre Gm and B♭, easier as Am at 5; C behind capo 10
        // plays D shapes, easier as G at 5, no capo's C ranking no easier;
        // A behind capo 7 plays D shapes and E behind capo 4 C shapes,
        // easier as G at 2 and D at 2
        #expect(advice.fret == fret)
        #expect(advice.shapes.value == shapes)
    }

    /// A capo on the 12th fret plays the song's own shapes an octave up:
    /// with none, the same shapes have the whole neck, so it comes off.
    @Test(arguments: [
        (0, false), (2, false), (4, false), (7, false), (9, false), (4, true), (9, true),
    ])
    func aCapoOnTheTwelfthFretComesOffForTheSameShapes(tonic: Int, minor: Bool) throws {
        // Act
        let advice = try #require(
            Capo.easier(than: 12, tonic: PitchClass(tonic), isMinor: minor))

        // Assert: C, D, E, G, A, E minor and A minor, each its own shapes
        #expect(advice.fret == 0)
        #expect(advice.shapes.value == tonic)
    }

    /// Past the 7th fret a capo cramps the frets too much to help, so one
    /// there is always brought down: to the move whose shapes rank as easy
    /// or easier where one costs less, else to the easiest capo.
    @Test(arguments: [
        (3, false, 8, 1, 2), (4, false, 9, 0, 4), (5, false, 10, 3, 2), (6, false, 11, 4, 2),
        (0, true, 8, 3, 9), (1, true, 9, 4, 9), (2, true, 10, 5, 9), (3, true, 11, 6, 9),
        (9, false, 9, 2, 7),
    ])
    func aCapoAboveTheSeventhFretIsBroughtDown(
        tonic: Int, minor: Bool, current: Int, fret: Int, shapes: Int
    ) throws {
        // Act
        let advice = try #require(
            Capo.easier(than: current, tonic: PitchClass(tonic), isMinor: minor))

        // Assert: E♭, E, F and F♯ behind capos 8 to 11 play G shapes, the
        // easiest there are, and are brought to their easiest: D at 1,
        // none, D at 3, D at 4; C, C♯, D and E♭ minor behind 8 to 11 play
        // Em shapes, and are brought to Am at 3 to 6; A behind capo 9
        // plays C shapes, and is brought to the move, G at 2, not to the
        // easiest, none
        #expect(advice.fret == fret)
        #expect(advice.shapes.value == shapes)
    }

    /// A capo up to the 7th fret whose shapes rank easier than every
    /// cheaper move's is left where it is: an open key needs none, and a
    /// capo whose shapes are easier isn't moved, though another fret costs
    /// less: a teacher never moves it, on, off or along the neck.
    @Test(arguments: [
        (7, false, 0), (9, false, 2), (4, false, 2), (10, false, 3), (9, true, 0), (0, false, 5),
        (2, true, 5), (9, true, 5), (1, false, 6), (11, true, 7),
    ])
    func aCapoAsEasyAsTheEasiestIsLeftWhereItIs(tonic: Int, minor: Bool, current: Int) {
        // Act
        let advice = Capo.easier(than: current, tonic: PitchClass(tonic), isMinor: minor)

        // Assert: G with none; A behind capo 2, G shapes; E behind capo 2,
        // D shapes; B♭ behind capo 3, G shapes; A minor with none; C behind
        // capo 5, G shapes, which miss C's barre F; D minor behind capo 5,
        // Am shapes, which miss its barre Gm and B♭; A minor behind capo
        // 5, Em shapes, which miss its F; C♯ behind capo 6, G shapes,
        // which capo 1's C shapes rank no easier than; B minor behind capo
        // 7, Em shapes, which miss capo 2's F, as high as advice goes
        #expect(advice == nil)
    }

    /// The capo to offer for a key as shown: G major behind capo 2 is
    /// easier with none, and A minor up a fret with no capo is easier at 1.
    @Test(arguments: [
        (ModalScale(home: PitchClass(7), mode: .ionian), KeyShift.none, 2, 0, "G"),
        (ModalScale(home: PitchClass(9), mode: .aeolian), KeyShift.up(1), 0, 1, "Am"),
    ])
    func theCapoToOfferFollowsTheKey(
        key: ModalScale, shift: KeyShift, current: Int, fret: Int, shapes: String
    ) throws {
        // Act
        let advice = try #require(Capo.easier(than: current, for: key, movedBy: shift))

        // Assert
        #expect(advice.fret == fret)
        #expect(advice.shapes == shapes)
    }

    /// An open tuning's shapes are its own, so no capo is advised for
    /// standard's on it.
    @Test func anOpenTuningGetsNoCapoAdvice() {
        // Arrange: a song in B♭, which standard plays as G at capo 3
        let key = ModalScale(home: PitchClass(10), mode: .ionian)

        // Act
        let easiest = Capo.easiest(for: key, movedBy: .none, in: .openG)
        let easier = Capo.easier(than: 0, for: key, movedBy: .none, in: .openG)

        // Assert
        #expect(easiest == nil)
        #expect(easier == nil)
    }

    /// Where to find a note heard in the song, lowest on the neck: a
    /// string a novice can name, and a fret.
    @Test(arguments: [
        (43, 0, "the low E string, fret 3"), (59, 0, "the open B string"),
        (64, 0, "the open high E string"), (40, 0, "the open low E string"),
        (59, 2, "the G string, fret 4 (2 above the capo)"), (61, 2, "the B string at the capo"),
    ])
    func aNoteIsFoundLowestOnTheNeck(midi: Int, capo: Int, place: String) {
        // Act & Assert
        #expect(GuitarTuning.standard.place(ofNote: midi, capo: capo) == place)
    }

    @Test func aStringWhoseNameRepeatsInTheMiddleIsNumbered() {
        // Act: D3 in open D, D A D F♯ A D
        let place = GuitarTuning.openD.place(ofNote: 50, capo: 0)

        // Assert
        #expect(place == "the open 4th string (D)")
    }

    /// Low and high are the lowest and highest strings alone: open G's
    /// second G is its 3rd string, DADGAD's second A its 2nd.
    @Test(arguments: [
        (GuitarTuning.openG, 55, "the open 3rd string (G)"),
        (GuitarTuning.openG, 43, "the open 5th string (G)"),
        (GuitarTuning.dadgad, 57, "the open 2nd string (A)"),
        (GuitarTuning.dadgad, 62, "the open high D string"),
    ])
    func onlyTheOuterStringsAreLowAndHigh(tuning: GuitarTuning, midi: Int, place: String) {
        // Act & Assert
        #expect(tuning.place(ofNote: midi, capo: 0) == place)
    }

    /// What retuning asks of a guitar in standard, string by string.
    @Test(arguments: [
        (GuitarTuning.dropD, "tune your low E string down to D (2 frets lower)"),
        (GuitarTuning.halfStepDown, "tune every string down 1 fret"),
        (
            GuitarTuning.openG,
            "tune your low E string down to D (2 frets lower), your A string down to G (2 frets lower) and your high E string down to D (2 frets lower)"
        ),
        (
            GuitarTuning.openE,
            "tune your A string up to B (2 frets higher), your D string up to E (2 frets higher) and your G string up to G♯ (1 fret higher)"
        ),
    ])
    func retuningSaysWhichStringsMoveAndHowFar(tuning: GuitarTuning, words: String) {
        // Act & Assert
        #expect(tuning.retuning(from: .standard) == words)
    }

    @Test func aTuningNeedsNoRetuningFromItself() {
        // Act & Assert
        #expect(GuitarTuning.dropD.retuning(from: .dropD) == nil)
    }

    @Test(arguments: [30, 90])
    func aNoteOffTheNeckHasNoPlace(midi: Int) {
        // Act & Assert: below the low string, or past fret 12
        #expect(GuitarTuning.standard.place(ofNote: midi, capo: 0) == nil)
    }
}
