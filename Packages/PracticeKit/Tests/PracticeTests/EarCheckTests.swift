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
        .majorOrMinor, .mode, .majorOrMinor, .mode, .mode,
    ]

    private static func answer(_ check: EarCheck, _ heard: [EarCheck.Sound]) -> EarCheck {
        heard.reduce(check) { $0.answering($1) }
    }

    /// The fixture's answers with the rounds at `wrong` answered the
    /// other way.
    private static func answers(wrongAt wrong: Set<Int>) -> [EarCheck.Sound] {
        rounds.indices.map { index in
            guard wrong.contains(index) else { return rounds[index] }
            return rounds[index] == .mode ? .majorOrMinor : .mode
        }
    }

    @Test func nineRightOfTenPasses() {
        // Act: the last answer wrong
        let check = Self.answer(EarCheck(rounds: Self.rounds), Self.answers(wrongAt: [9]))

        // Assert
        #expect(check.state == .done(right: 9))
        #expect(check.isPassed)
    }

    @Test func eightRightIsNotYet() {
        // Act: the first and last wrong
        let check = Self.answer(EarCheck(rounds: Self.rounds), Self.answers(wrongAt: [0, 9]))

        // Assert
        #expect(check.state == .done(right: 8))
        #expect(!check.isPassed)
    }

    @Test func eachRoundSaysWhatItPlays() {
        // Act
        let check = Self.answer(EarCheck(rounds: Self.rounds), [.mode])

        // Assert: round 2 of 10 plays the major or minor, one right so far
        #expect(check.state == .asking(round: 1, right: 1))
        #expect(check.playing == .majorOrMinor)
    }

    @Test(arguments: [
        ([EarCheck.Sound.mode], EarCheck.Answered(played: .mode, wasRight: true)),
        ([.mode, .mode], EarCheck.Answered(played: .majorOrMinor, wasRight: false)),
    ])
    func eachAnswerSaysWhatItsRoundPlayed(
        _ heard: [EarCheck.Sound], _ said: EarCheck.Answered
    ) {
        // Act
        let check = Self.answer(EarCheck(rounds: Self.rounds), heard)

        // Assert
        #expect(check.lastAnswered == said)
    }

    @Test func noRoundIsSaidBeforeTheFirstAnswer() {
        // Act
        let check = EarCheck(rounds: Self.rounds)

        // Assert
        #expect(check.lastAnswered == nil)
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
    func aRandomCheckStartsOnItsFirstRound(seed: Int) {
        // Arrange
        var generator = SplitMix(state: UInt64(seed))

        // Act
        let check = EarCheck.random(using: &generator)

        // Assert
        #expect(check.rounds.count == EarCheck.roundCount)
        #expect(check.state == .asking(round: 0, right: 0))
    }

    @Test func aCheckTriedAgainCountsTheMissesInARow() {
        // Arrange: a check missed, the first and last wrong
        var generator = SplitMix(state: 7)
        let missed = Self.answer(EarCheck(rounds: Self.rounds), Self.answers(wrongAt: [0, 9]))

        // Act: tried again, and every round of it missed
        let again = missed.again(using: &generator)
        let missedAgain = Self.answer(
            again, again.rounds.map { $0 == .mode ? .majorOrMinor : .mode })

        // Assert
        #expect(missed.missesInARow == 1)
        #expect(again.missesInARow == 1)
        #expect(missedAgain.missesInARow == 2)
    }

    @Test func aPassEndsTheMissesInARow() {
        // Arrange: passed after a miss
        var generator = SplitMix(state: 7)
        let passed = Self.answer(EarCheck(rounds: Self.rounds, missesBefore: 1), Self.rounds)

        // Act
        let again = passed.again(using: &generator)

        // Assert
        #expect(passed.missesInARow == 0)
        #expect(again.missesInARow == 0)
    }

    /// Every way of answering without hearing, a fixed run of answers,
    /// passes under 2% of random checks: a student who can't tell the mode
    /// from major or minor doesn't pass by luck. Ten thousand checks drawn
    /// by a seeded generator stand for the draw.
    @Test func noGuessPassesOneCheckInFifty() throws {
        // Arrange: how often each run of sounds is drawn
        var generator = SplitMix(state: 2026)
        var drawn: [[EarCheck.Sound]: Int] = [:]
        let draws = 10_000
        for _ in 0..<draws { drawn[EarCheck.random(using: &generator).rounds, default: 0] += 1 }
        let length = try #require(drawn.keys.first?.count)

        // Act: each guess, a run of answers, against each run drawn
        let guesses = (0..<(1 << length)).map { bits in
            (0..<length).map { (bits >> $0) & 1 == 1 ? EarCheck.Sound.mode : .majorOrMinor }
        }
        let passes = guesses.map { guess in
            drawn.reduce(0) { sum, entry in
                let check = guess.reduce(EarCheck(rounds: entry.key)) { $0.answering($1) }
                return sum + (check.isPassed ? entry.value : 0)
            }
        }

        // Assert
        let worst = Double(passes.max() ?? 0) / Double(draws)
        #expect(worst < 0.02, "the luckiest guess passes \(worst * 100)% of checks")
    }
}
