import Practice
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()

/// A whole-song step whose minutes can't hold the whole runs that pass it
/// says so as it opens, and what to do with the time instead.
struct WholeRunsTimeTests {
    private static let wholeHarborRoad = SongFocus.whole(harborRoad)
    private static let chorus = SongFocus.part(
        harborRoad, .init(id: "chorus-id", name: "Chorus", seconds: 2...4))

    @Test(arguments: [
        (
            bpm: 72 as Int?,
            line: "5 whole runs at 72 BPM take about 22 minutes, more than this step's 4."
                + " Loop the hardest part to 5 clean today, then play the whole song once."
        ),
        (
            bpm: nil,
            line: "5 whole runs take about 22 minutes, more than this step's 4."
                + " Loop the hardest part to 5 clean today, then play the whole song once."
        ),
    ])
    func runsLongerThanTheStepSaySo(bpm: Int?, line: String) {
        // Arrange: a 3:24 song slowed to 72 of 92 BPM plays in 4:21
        let coach = RepCoach(for: .song(Self.wholeHarborRoad))

        // Act
        let said = coach.wholeRunsLine(runSeconds: 261, atBPM: bpm, stepMinutes: 4)

        // Assert
        #expect(said == line)
    }

    @Test(arguments: [(runSeconds: 120.0, stepMinutes: 10), (runSeconds: 261, stepMinutes: 22)])
    func runsThatFitSayNothing(runSeconds: Double, stepMinutes: Int) {
        // Arrange
        let coach = RepCoach(for: .song(Self.wholeHarborRoad))

        // Act
        let said = coach.wholeRunsLine(
            runSeconds: runSeconds, atBPM: 72, stepMinutes: stepMinutes)

        // Assert
        #expect(said == nil)
    }

    @Test func aPartsStepPassesOnThePartSoSaysNothing() {
        // Arrange
        let coach = RepCoach(for: .song(Self.chorus))

        // Act
        let said = coach.wholeRunsLine(runSeconds: 261, atBPM: 72, stepMinutes: 4)

        // Assert
        #expect(said == nil)
    }

    @Test func theEyesClosedStepClosingTheSessionSaysNothing() {
        // Arrange
        let coach = RepCoach(for: .eyesClosed(Self.wholeHarborRoad))

        // Act
        let said = coach.wholeRunsLine(runSeconds: 261, atBPM: 72, stepMinutes: 2)

        // Assert
        #expect(said == nil)
    }

    @Test func aPassedStepSaysNothing() {
        // Arrange
        var coach = RepCoach(for: .song(Self.wholeHarborRoad))
        coach.record(.miss)
        for _ in 1...5 { coach.record(.clean, over: .wholeSong) }

        // Act
        let said = coach.wholeRunsLine(runSeconds: 261, atBPM: 72, stepMinutes: 4)

        // Assert
        #expect(coach.hasPassed)
        #expect(said == nil)
    }
}
