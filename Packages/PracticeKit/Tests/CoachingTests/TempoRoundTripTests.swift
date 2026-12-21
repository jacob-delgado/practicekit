import Coaching
import PracticeVocabulary
import Testing

/// A run kept at the BPM it showed, and a goal kept at the BPM typed, read
/// back as those BPM on any song, at any speed the player goes to: runs,
/// goals and reads round against the same full speed.
struct TempoRoundTripTests {
    /// Full speeds as import finds them, a fraction near a half among them,
    /// with each whole BPM from half speed to the player's fastest, 1.25.
    private static let cases: [(Double, Int)] = [92.5, 92.4, 120.5, 61.49, 100]
        .flatMap { fullSpeed in
            let whole = Int(fullSpeed.rounded())
            return (whole / 2...whole * 5 / 4).map { (fullSpeed, $0) }
        }

    @Test(arguments: cases)
    func aRunReadsBackAtTheBPMItShowed(fullSpeed: Double, shownBPM: Int) throws {
        // Arrange
        let tempo = SongTempo(foundBPM: fullSpeed)
        let played = HowPlayed(tempoBPM: shownBPM, fullSpeedBPM: tempo.fullSpeedBPM)

        // Act
        let kept = played.repTempo(in: .song, clickBPM: nil)

        // Assert
        guard case .song(let speed) = kept else { throw Unmeasured() }
        #expect(tempo.bpm(atSpeed: speed) == shownBPM)
    }

    @Test(arguments: cases)
    func aGoalReadsBackAtItsBPMAndARunAtItReachesIt(fullSpeed: Double, goalBPM: Int) throws {
        // Arrange
        let tempo = SongTempo(foundBPM: fullSpeed)
        let atIt = HowPlayed(tempoBPM: goalBPM, fullSpeedBPM: tempo.fullSpeedBPM)
        let under = HowPlayed(tempoBPM: goalBPM - 1, fullSpeedBPM: tempo.fullSpeedBPM)

        // Act
        let goal = try #require(
            TempoTarget.aimed(atBPM: goalBPM, on: .song(SongID()), songTempo: tempo))

        // Assert
        guard case .speed(let speed) = goal else { throw Unmeasured() }
        #expect(tempo.bpm(atSpeed: speed) == goalBPM)
        #expect(goal.isReached(by: atIt.repTempo(in: .song, clickBPM: nil), on: tempo))
        #expect(!goal.isReached(by: under.repTempo(in: .song, clickBPM: nil), on: tempo))
    }

    /// A tempo a case expected kept as a share of full speed was kept
    /// otherwise.
    private struct Unmeasured: Error {}
}
