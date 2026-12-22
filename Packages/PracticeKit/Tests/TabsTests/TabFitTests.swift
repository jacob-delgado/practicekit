import Tabs
import Testing
import Theory

/// Whether a tab's frets, as written, sound with the song on the guitar as
/// it's set: its tuning and capo, and the song as Key moved it.
struct TabFitTests {
    struct Case: CustomTestStringConvertible, Sendable {
        let tab: GuitarTuning
        let guitar: GuitarSetup
        let shift: KeyShift
        let fit: TabFit
        var testDescription: String { "\(tab) tab, \(guitar.described), Key \(shift.semitones)" }
    }

    @Test(arguments: [
        Case(tab: .standard, guitar: GuitarSetup(), shift: .none, fit: .fits),
        Case(
            tab: .standard, guitar: GuitarSetup(), shift: .up(2),
            fit: .off(frets: -2, capo: 2, key: KeyShift.none)),
        Case(
            tab: .standard, guitar: GuitarSetup(capo: 2), shift: .none,
            fit: .off(frets: 2, capo: 0, key: .up(2))),
        Case(tab: .standard, guitar: GuitarSetup(capo: 2), shift: .up(2), fit: .fits),
        Case(
            tab: .halfStepDown, guitar: GuitarSetup(), shift: .none,
            fit: .off(frets: 1, capo: nil, key: .up(1))),
        Case(tab: .halfStepDown, guitar: GuitarSetup(), shift: .up(1), fit: .fits),
        Case(
            tab: .halfStepDown, guitar: GuitarSetup(tuning: .halfStepDown), shift: .none, fit: .fits
        ),
        Case(tab: .dropD, guitar: GuitarSetup(), shift: .none, fit: .otherTuning(.dropD)),
        Case(
            tab: .dropD, guitar: GuitarSetup(tuning: .dropD), shift: .up(2),
            fit: .off(frets: -2, capo: 2, key: KeyShift.none)),
        Case(
            tab: .standard, guitar: GuitarSetup(capo: 5), shift: .down(2),
            fit: .off(frets: -5, capo: nil, key: .down(7))),
    ])
    func theTabFitsWhenItsFretsSoundWithTheSong(_ example: Case) {
        // Act
        let fit = TabFit(strings: example.tab.midi, guitar: example.guitar, shift: example.shift)

        // Assert
        #expect(fit == example.fit)
    }

    @Test func aTuningTheAppDoesntNameIsStillAnotherTuning() {
        // Arrange: standard with its top string down to D
        let strings = Array(GuitarTuning.standard.midi.dropLast()) + [62]

        // Act
        let fit = TabFit(strings: strings, guitar: GuitarSetup(), shift: .none)

        // Assert
        #expect(fit == .otherTuning(nil))
    }

    /// A bass part, or a seven-string guitar's, isn't a guitar retuned.
    @Test(arguments: [[28, 33, 38, 43], [35] + GuitarTuning.standard.midi])
    func aPartWithAnotherNumberOfStringsIsAnotherInstrument(strings: [Int]) {
        // Act
        let fit = TabFit(strings: strings, guitar: GuitarSetup(), shift: .none)

        // Assert
        #expect(fit == .otherInstrument)
    }

    /// An octave off and a capo besides: the advice is the capo, not a
    /// move of ten frets.
    @Test func aTabAnOctaveOffIsPutRightByItsNearestMove() {
        // Arrange
        let strings = GuitarTuning.standard.midi.map { $0 + 12 }

        // Act
        let fit = TabFit(strings: strings, guitar: GuitarSetup(capo: 2), shift: .none)

        // Assert
        #expect(fit == .off(frets: 2, capo: 0, key: .up(2)))
    }

    /// Written an octave off, its frets still play the song's notes.
    @Test func aTabWrittenAnOctaveOffFits() {
        // Arrange
        let strings = GuitarTuning.standard.midi.map { $0 + 12 }

        // Act
        let fit = TabFit(strings: strings, guitar: GuitarSetup(), shift: .none)

        // Assert
        #expect(fit == .fits)
    }
}
