import Testing
import Theory

struct GuitarSetupTests {
    @Test(arguments: [
        (GuitarSetup(), "Standard"), (GuitarSetup(tuning: .dropD, capo: 1), "Drop D, capo 1"),
    ])
    func aSetupIsItsTuningAndCapo(setup: GuitarSetup, described: String) {
        // Act & Assert
        #expect(setup.described == described)
    }

    /// Between two songs of a setlist.
    @Test(arguments: [
        (GuitarSetup(), GuitarSetup(), String?.none),
        (GuitarSetup(), GuitarSetup(tuning: .dropD, capo: 1), "Retune to Drop D, capo on 1"),
        (GuitarSetup(tuning: .dropD, capo: 1), GuitarSetup(), "Retune to Standard, capo off"),
        (GuitarSetup(capo: 2), GuitarSetup(tuning: .dropD, capo: 2), "Retune to Drop D"),
        (GuitarSetup(), GuitarSetup(capo: 2), "Capo on 2"),
        (GuitarSetup(capo: 2), GuitarSetup(capo: 3), "Move the capo to 3"),
        (GuitarSetup(capo: 2), GuitarSetup(), "Capo off"),
    ])
    func theChangeFromTheSongBeforeIsSaid(
        previous: GuitarSetup, next: GuitarSetup, change: String?
    ) {
        // Act & Assert
        #expect(next.change(from: previous) == change)
    }
}
