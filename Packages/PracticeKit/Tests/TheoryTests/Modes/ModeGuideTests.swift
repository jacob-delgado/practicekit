import Testing
import Theory

struct ModeGuideTests {
    private static let everyHome = (0..<12).map { PitchClass($0) }

    @Test(arguments: Mode.allCases)
    func eachBackingFitsOnlyItsOwnMode(mode: Mode) {
        // Act
        let fits = Self.everyHome.map { home -> (Bool, [Mode]) in
            let backing = ModeGuide.backing(home: home, mode: mode).flatMap(\.chord.pitches)
            let fitting = Mode.allCases.filter { other in
                Set(backing).isSubset(of: ModalScale(home: home, mode: other).pitches)
            }
            return (fitting == [mode], fitting)
        }

        // Assert: its chords fit it and no other mode on the same home
        let wrong = fits.filter { !$0.0 }.map(\.1)
        #expect(wrong.isEmpty, "\(mode): \(wrong)")
    }

    @Test func homeTakesTwoBarsAndTheColorChordSitsBesideIt() throws {
        // Act
        let mixolydian = ModeGuide.backing(
            home: try #require(PitchClass(name: "G")), mode: .mixolydian)
        let lydian = ModeGuide.backing(home: try #require(PitchClass(name: "G")), mode: .lydian)

        // Assert: G for two bars, then F over a G bass, a step below; A a step above
        #expect(mixolydian.map(\.bars) == [2, 2])
        #expect(mixolydian.map(\.symbol) == ["G", "F/G"])
        #expect(mixolydian[1].rootMIDI < mixolydian[0].rootMIDI)
        #expect(lydian[1].rootMIDI > lydian[0].rootMIDI)
    }

    @Test func onlyASlashChordIsExplainedInWords() throws {
        // Act
        let backing = ModeGuide.backing(
            home: try #require(PitchClass(name: "G")), mode: .mixolydian)

        // Assert: G is read as it is; F/G is said
        #expect(backing.map(\.slashExplained) == [nil, "F/G, an F chord over G in the bass"])
        #expect(backing.map(\.explained) == ["G", "F/G, an F chord over G in the bass"])
    }

    @Test func theFourModesToDrillEachHaveAColorNote() {
        // Act
        let drilled = Mode.allCases.filter(\.isDrilled)

        // Assert
        #expect(drilled == [.lydian, .mixolydian, .dorian, .phrygian])
    }

    @Test(arguments: Mode.allCases.filter { !$0.isYardstick })
    func theSummaryNamesTheComputedChange(mode: Mode) {
        // Act
        let summary = ModeGuide.summary(of: mode)
        let degrees = ModalScale(home: PitchClass(0), mode: mode).changes.map(\.degree)

        // Assert
        #expect(degrees.allSatisfy { summary.contains($0) }, "\(summary) \(degrees)")
    }

    @Test(arguments: Mode.allCases.filter { !$0.isYardstick })
    func theSummarySaysTheChangeInTheCardsWords(mode: Mode) {
        // Arrange
        let degrees = ModalScale(home: PitchClass(0), mode: mode).changes.map(\.degree)

        // Act
        let summary = ModeGuide.summary(of: mode)

        // Assert: Lydian's "raised 4th", never a "sharp 4th" elsewhere
        let words = degrees.map(ModalScale.Change.words(for:))
        #expect(words.allSatisfy { summary.contains($0) }, "\(summary) \(words)")
    }
}
