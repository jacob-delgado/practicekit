import Practice
import Testing

struct EarCheckTests {
    /// A seeded generator, so a random check is the same each run.
    private struct SplitMix: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    private static let rounds: [EarCheck.Sound] = [
        .mode, .majorOrMinor, .mode, .mode, .majorOrMinor,
    ]

    private static func answer(_ check: EarCheck, _ heard: [EarCheck.Sound]) -> EarCheck {
        heard.reduce(check) { $0.answering($1) }
    }

    @Test func fourRightOfFivePasses() {
        // Act: the last answer wrong
        let check = Self.answer(
            EarCheck(rounds: Self.rounds), [.mode, .majorOrMinor, .mode, .mode, .mode])

        // Assert
        #expect(check.state == .done(right: 4))
        #expect(check.isPassed)
    }

    @Test func threeRightIsNotYet() {
        // Act: the first and last wrong
        let check = Self.answer(
            EarCheck(rounds: Self.rounds), [.majorOrMinor, .majorOrMinor, .mode, .mode, .mode])

        // Assert
        #expect(check.state == .done(right: 3))
        #expect(!check.isPassed)
    }

    @Test func eachRoundSaysWhatItPlays() {
        // Act
        let check = Self.answer(EarCheck(rounds: Self.rounds), [.mode])

        // Assert: round 2 of 5 plays the major or minor, one right so far
        #expect(check.state == .asking(round: 1, right: 1))
        #expect(check.playing == .majorOrMinor)
    }

    @Test func aFinishedCheckTakesNoMoreAnswers() {
        // Arrange
        let done = Self.answer(EarCheck(rounds: Self.rounds), Self.rounds)

        // Act
        let after = done.answering(.mode)

        // Assert
        #expect(after == done)
        #expect(after.playing == nil)
    }

    @Test(arguments: 0..<20)
    func aRandomCheckHasFiveRoundsWithEachSoundAtLeastTwice(seed: Int) {
        // Arrange
        var generator = SplitMix(state: UInt64(seed))

        // Act
        let check = EarCheck.random(using: &generator)

        // Assert
        #expect(check.rounds.count == 5)
        #expect(check.rounds.filter { $0 == .mode }.count >= 2)
        #expect(check.rounds.filter { $0 == .majorOrMinor }.count >= 2)
        #expect(check.state == .asking(round: 0, right: 0))
    }
}
