import Practice
import Testing

struct GateCoachTests {
    private static let scale: [GatePart] = [.oneNotePerClick, .twoNotesPerClick, .eyesClosed]
    private static let mode: [GatePart] = [.shape, .sound, .ear]

    @Test func fiveCleanInARowPassTheFirstPartAndTheNextStartsFromNothing() {
        // Arrange
        var coach = GateCoach(gate: Self.scale, passed: [])

        // Act: five clean at 80
        let passed = (1...5).map { _ in coach.record(.clean, tempoBPM: 80) }

        // Assert: the fifth passed it; two notes a click is next, at none yet
        #expect(coach.target == 5)
        #expect(passed == [.counted, .counted, .counted, .counted, .passed(.oneNotePerClick)])
        #expect(coach.current == .twoNotesPerClick && coach.streak == 0)
    }

    @Test func aMissStartsTheCountAgain() {
        // Arrange: three clean at 80
        var coach = GateCoach(gate: Self.scale, passed: [])
        for _ in 1...3 { coach.record(.clean, tempoBPM: 80) }

        // Act
        let counted = coach.record(.miss, tempoBPM: 80)

        // Assert
        #expect(counted == .startedAgain)
        #expect(coach.streak == 0)
    }

    @Test func aSlowerCleanRunHoldsTheCount() {
        // Arrange: three clean at 80
        var coach = GateCoach(gate: Self.scale, passed: [])
        for _ in 1...3 { coach.record(.clean, tempoBPM: 80) }

        // Act: clean at 70, then with the click off, then at 80 twice
        let slower = coach.record(.clean, tempoBPM: 70)
        let unclicked = coach.record(.clean, tempoBPM: nil)
        let held = coach.streak
        let passed = (1...2).map { _ in coach.record(.clean, tempoBPM: 80) }

        // Assert: neither added nor reset; the two at 80 made five
        #expect(slower == .held(underBPM: 80))
        #expect(unclicked == .held(underBPM: 80))
        #expect(held == 3)
        #expect(passed == [.counted, .passed(.oneNotePerClick)])
    }

    @Test func eachPartCountsAtItsOwnTempo() {
        // Arrange: one note a click passed; two notes a click is at 60
        var coach = GateCoach(gate: Self.scale, passed: [.oneNotePerClick])

        // Act
        let passed = (1...5).map { _ in coach.record(.clean, tempoBPM: 60) }

        // Assert
        #expect(passed.last == .passed(.twoNotesPerClick))
        #expect(coach.current == .eyesClosed)
    }

    @Test func eyesClosedCountsAtAnyTempo() {
        // Arrange
        var coach = GateCoach(gate: Self.scale, passed: [.oneNotePerClick, .twoNotesPerClick])

        // Act
        let passed = (1...5).map { _ in coach.record(.clean, tempoBPM: nil) }

        // Assert: the gate is passed
        #expect(passed.last == .passed(.eyesClosed))
        #expect(coach.current == nil && coach.isPassed)
    }

    @Test func theEarCheckIsLeftToGradeItself() {
        // Arrange: a mode with its shape and sound passed
        var coach = GateCoach(gate: Self.mode, passed: [.shape, .sound])

        // Act
        let passed = coach.record(.clean, tempoBPM: 80)

        // Assert: runs pass nothing; the ear check still wants passing
        #expect(passed == nil && coach.current == nil && !coach.isPassed)
    }

    @Test func aModesShapeCountsFromItsSlowerClick() {
        // Arrange: the shape is one note a click at 80, then two at 60
        var coach = GateCoach(gate: Self.mode, passed: [])

        // Act
        let passed = (1...5).map { _ in coach.record(.clean, tempoBPM: 60) }

        // Assert
        #expect(passed.last == .passed(.shape) && coach.current == .sound)
    }

    @Test(arguments: [
        (0, "5 clean in a row to go"), (3, "3 clean in a row, 2 to go"),
        (4, "4 clean in a row, 1 to go"), (5, "5 clean in a row"), (7, "7 clean in a row"),
    ])
    func aPartsCountSaysWhatIsLeft(clean: Int, said: String) {
        // Arrange
        let target = 5

        // Act
        let count = GateCoach.count(clean: clean, of: target)

        // Assert
        #expect(count == said)
    }

    @Test(arguments: [
        (
            Int?.some(70), 3,
            "Clean at 70 BPM: under 80, so it doesn't count. Your 3 in a row stand."
        ),
        (
            Int?.some(70), 1,
            "Clean at 70 BPM: under 80, so it doesn't count. Your 1 in a row stands."
        ),
        (Int?.some(70), 0, "Clean at 70 BPM: under 80, so it doesn't count."),
        (
            Int?.none, 2,
            "Clean with the click off: only runs to the click at 80 BPM or faster count. Your 2 in a row stand."
        ),
    ])
    func aHeldRunSaysWhyItDidNotCount(tempo: Int?, standing: Int, said: String) {
        // Arrange
        let slowestBPM = 80

        // Act
        let line = GateCoach.held(atBPM: tempo, underBPM: slowestBPM, standing: standing)

        // Assert
        #expect(line == said)
    }

    /// What VoiceOver hears as a run is marked on a scale's gate: the
    /// count as the scale's page shows it after the run, never the
    /// session coach's, which counts a slower run the gate holds.
    @Test(arguments: [
        ([Rep](), Rep.clean, 80, "Clean: 1 clean in a row, 4 to go."),
        ([.clean, .clean], .miss, 80, "Miss: 5 clean in a row to go."),
        (
            [.clean, .clean], .clean, 70,
            "Clean at 70 BPM: under 80, so it doesn't count. Your 2 in a row stand."
        ),
        ([.clean, .clean, .clean, .clean], .clean, 80, "Clean. Passed: 5 clean in a row."),
    ])
    func aMarkOnTheGateSaysTheCountItsPageShows(
        before: [Rep], rep: Rep, bpm: Int, said: String
    ) {
        // Arrange
        var coach = GateCoach(gate: Self.scale, passed: [])
        for earlier in before { coach.record(earlier, tempoBPM: 80) }

        // Act
        let counted = coach.record(rep, tempoBPM: bpm)
        let words = counted.map { coach.markSaid($0, atBPM: bpm) }

        // Assert
        #expect(words == said)
    }
}
