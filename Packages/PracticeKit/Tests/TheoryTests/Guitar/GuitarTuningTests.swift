import Testing
import Theory

struct GuitarTuningTests {
    @Test(arguments: [
        (GuitarTuning.standard, "E A D G B E"), (.halfStepDown, "E♭ A♭ D♭ G♭ B♭ E♭"),
        (.wholeStepDown, "D G C F A D"), (.dropD, "D A D G B E"), (.openG, "D G D G B D"),
        (.dadgad, "D A D G A D"), (.dropCSharp, "C♯ G♯ C♯ F♯ A♯ D♯"),
    ])
    func eachTuningNamesItsStringsLowFirst(tuning: GuitarTuning, names: String) {
        // Act & Assert
        #expect(tuning.stringNames.joined(separator: " ") == names)
    }

    @Test func onlyEFlatStandardIsWrittenInFlats() {
        // Act
        let inFlats = GuitarTuning.allCases.filter(\.isWrittenInFlats)

        // Assert
        #expect(inFlats == [.halfStepDown])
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
        (.cSharpStandard, -3), (.dropD, 0), (.dropCSharp, -1), (.dropC, -2),
    ])
    func chordShapesSoundAsFarAsTheUpperStringsAreTuned(tuning: GuitarTuning, offset: Int) {
        // Act & Assert
        #expect(tuning.shapesOffset == offset)
    }

    @Test func anOpenTuningsShapesAreItsOwn() {
        // Act
        let own = GuitarTuning.allCases.filter { $0.shapesOffset == nil }

        // Assert
        #expect(own == [.openG, .openD, .dadgad])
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
        #expect(shiftable == [.standard, .halfStepDown, .wholeStepDown, .cSharpStandard])
    }

    @Test(arguments: [
        (10, false, 3, 7), (0, false, 0, 0), (3, false, 1, 2), (5, true, 1, 4), (11, false, 4, 7),
        (9, true, 0, 9),
    ])
    func theEasiestCapoGivesOpenShapes(tonic: Int, minor: Bool, fret: Int, shapes: Int) throws {
        // Act
        let advice = try #require(Capo.easiest(tonic: PitchClass(tonic), isMinor: minor))

        // Assert: B♭ is G shapes at capo 3, C needs none, E♭ is D at 1,
        // F minor is Em at 1, B is G at 4, A minor needs none
        #expect(advice.fret == fret)
        #expect(advice.shapes.value == shapes)
    }
}
