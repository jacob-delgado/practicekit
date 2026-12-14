import Practice
import Testing

/// Whether Today says the song chosen is stuck, and at what.
struct SongMomentumTests {
    private static let rules = PracticeRules()
    private static let noPasses = Array(repeating: false, count: rules.stuckDays)

    @Test func aSongWhoseTempoHasntMovedIsStuckAtIt() {
        // Act
        let momentum = SongMomentum(
            .notMoving(atBPM: 84), passedByDay: [], sectionNames: [:], rules: Self.rules)

        // Assert
        #expect(momentum == .stuck(StuckTempo(bpm: 84, section: nil)))
        #expect(momentum.isStuck)
    }

    @Test func aSectionWhoseTempoHasntMovedIsNamed() {
        // Act
        let momentum = SongMomentum(
            .notMoving(atBPM: 60, section: "chorus"), passedByDay: [],
            sectionNames: ["chorus": "Chorus"], rules: Self.rules)

        // Assert
        #expect(
            momentum.stuckTempo
                == StuckTempo(bpm: 60, section: StuckTempo.Section(id: "chorus", name: "Chorus")))
    }

    @Test func aSongGettingFasterIsMoving() {
        // Act
        let momentum = SongMomentum(
            .moving, passedByDay: Self.noPasses, sectionNames: [:], rules: Self.rules)

        // Assert
        #expect(momentum == .moving)
        #expect(!momentum.isStuck)
        #expect(momentum.stuckTempo == nil)
    }

    @Test func withNoTempoASongWithoutAPassOnItsLastDaysIsStuckAtNone() {
        // Act
        let momentum = SongMomentum(
            .unknown, passedByDay: Self.noPasses, sectionNames: [:], rules: Self.rules)

        // Assert
        #expect(momentum == .stuck(nil))
        #expect(momentum.stuckTempo == nil)
    }

    @Test func withNoTempoAPassOnItsLastDaysIsMoving() {
        // Act
        let momentum = SongMomentum(
            .unknown, passedByDay: Self.noPasses.dropLast() + [true], sectionNames: [:],
            rules: Self.rules)

        // Assert
        #expect(momentum == .moving)
    }

    @Test func aSongNotWorkedOutIsntStuck() {
        // Act
        let momentum = SongMomentum.unread

        // Assert
        #expect(!momentum.isStuck)
        #expect(momentum.stuckTempo == nil)
    }
}
