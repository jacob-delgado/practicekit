import AudioEngine
import PracticeVocabulary
import Testing

struct SpeedNudgeTests {
    /// The method's step on a 120 BPM song, 5% of it: a pass at 114 makes
    /// 120 the next goal, one press away.
    private static let step = 6

    @Test func slowerTakesAStepOffFullSpeed() {
        // Act
        let slower = SongSettings.speed(1, nudged: .slower, stepBPM: Self.step, fullSpeedBPM: 120)

        // Assert
        #expect(abs(slower * 120 - 114) < 1e-9)
    }

    @Test func fasterReturnsToFullSpeedFromTheTempoSlowerLeft() {
        // Arrange: a song whose tempo isn't a multiple of its step
        let nudge = { (speed: Double, nudge: SpeedNudge) in
            SongSettings.speed(speed, nudged: nudge, stepBPM: 5, fullSpeedBPM: 92)
        }
        let twiceSlower = nudge(nudge(1, .slower), .slower)

        // Act
        let back = nudge(nudge(twiceSlower, .faster), .faster)

        // Assert
        #expect(abs(twiceSlower * 92 - 82) < 1e-9)
        #expect(back == 1)
    }

    /// A speed the slider left between stops moves to the next stop, so
    /// the keys bring it back onto the tempos the method asks for.
    @Test(arguments: [(SpeedNudge.slower, 108.0), (.faster, 114.0)])
    func aPressFromBetweenStopsLandsOnTheNext(nudge: SpeedNudge, tempo: Double) {
        // Arrange: 111 BPM, between 108 and 114
        let speed = 111.0 / 120

        // Act
        let nudged = SongSettings.speed(speed, nudged: nudge, stepBPM: Self.step, fullSpeedBPM: 120)

        // Assert
        #expect(abs(nudged * 120 - tempo) < 1e-9)
    }

    @Test(arguments: [(SpeedNudge.slower, 0.95), (.faster, 1.05)])
    func withoutATempoAPressMovesATwentieth(nudge: SpeedNudge, speed: Double) {
        // Act
        let nudged = SongSettings.speed(1, nudged: nudge, stepBPM: Self.step, fullSpeedBPM: nil)

        // Assert
        #expect(abs(nudged - speed) < 1e-9)
    }

    /// Without a tempo, presses land on exact twentieths, so five Slower
    /// presses are 75% exactly, as a 75% mix: 88.49999 BPM of a 118 song
    /// would read as 88 where the mix says 89, once a tempo is found.
    @Test(arguments: [(SpeedNudge.slower, 0.75), (.faster, 1.25)])
    func fivePressesWithoutATempoLandExactlyOnTheirStep(nudge: SpeedNudge, speed: Double) {
        // Act
        let nudged = (0..<5).reduce(1.0) { speed, _ in
            SongSettings.speed(speed, nudged: nudge, stepBPM: Self.step, fullSpeedBPM: nil)
        }

        // Assert
        #expect(nudged == speed)
    }

    /// A speed the slider left between twentieths moves to the next one.
    @Test(arguments: [(SpeedNudge.slower, 0.7), (.faster, 0.75)])
    func withoutATempoAPressFromBetweenTwentiethsLandsOnTheNext(
        nudge: SpeedNudge, speed: Double
    ) {
        // Act
        let nudged = SongSettings.speed(0.73, nudged: nudge, stepBPM: Self.step, fullSpeedBPM: nil)

        // Assert
        #expect(nudged == speed)
    }

    @Test(arguments: [(SpeedNudge.slower, 0.25), (.faster, 1.25)])
    func aPressStopsAtTheSlidersEnds(nudge: SpeedNudge, end: Double) {
        // Act
        let nudged = SongSettings.speed(end, nudged: nudge, stepBPM: 5, fullSpeedBPM: 92)

        // Assert
        #expect(nudged == end)
    }

    /// The slider moves a whole BPM at a time, and full speed is one of
    /// its stops whatever the tempo.
    @Test func theSliderOffersTheWholeTemposWithinItsRange() {
        // Act
        let tempos = SongSettings.tempoRange(fullSpeedBPM: 92)

        // Assert: a quarter of 92 is 23, and 5/4 of it 115
        #expect(tempos == 23...115)
    }
}
