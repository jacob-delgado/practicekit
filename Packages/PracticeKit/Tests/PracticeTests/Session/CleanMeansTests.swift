import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// What a clean run is, said beside Clean and Miss, by what is played.
struct CleanMeansTests {
    @Test(arguments: [
        (
            PracticeStep.drill(.scale(.nextOnPath)),
            "Clean: every note rings, no buzz, each one even, in time, no stops. Unsure? Call it a miss."
        ),
        (
            .drill(.changes(.fromSong)),
            "Clean: every string of the new chord rings (those marked × stay silent). Unsure? Call it a miss."
        ),
        (
            .drill(.warmUp),
            "Clean: every note clear and even, in time, no stops. Unsure? Call it a miss."
        ),
        (
            .song(.whole(songA)),
            "Clean: right notes, each clear, no stray strings, in time, no stops. Unsure? Call it a miss."
        ),
        (.review, "Clean: nothing a listener would notice. Unsure? Call it a miss."),
        (
            .scaleFromMemory(.nextOnPath),
            "Clean: up and down without stopping, in the shape; one slipped note still counts. Unsure? Call it a miss."
        ),
    ])
    func eachStepSaysWhatACleanRunOfItIs(step: PracticeStep, means: String) {
        // Act & Assert: only a chord board marks strings ×; a review's
        // run through is judged as a listener would hear it
        #expect(step.cleanMeans == means)
    }
}
