import Practice
import PracticeVocabulary
import Testing

/// A slow-down taken is kept as a share of the song's full speed, so it
/// reads as a BPM at the song's tempo now, a corrected one too.
struct SlowDownShareTests {
    @Test func aSlowDownIsKeptAsItsShareOfFullSpeed() {
        // Arrange
        let suggestion = Suggestion(.slowDownBy, action: .slowDown(.bpm(9)))

        // Act
        let share = suggestion.slowDownShare(ofFullSpeed: 90)

        // Assert
        #expect(share == 0.1)
    }

    @Test(arguments: [90, nil] as [Int?])
    func aSlowDownByAShareOfFullSpeedKeepsItWhateverTheTempo(fullSpeed: Int?) {
        // Arrange
        let suggestion = Suggestion(.slowDownBy, action: .slowDown(.shareOfFullSpeed(0.1)))

        // Act
        let share = suggestion.slowDownShare(ofFullSpeed: fullSpeed)

        // Assert
        #expect(share == 0.1)
    }

    @Test(arguments: [
        (Suggestion(.slowDownBy, action: .slowDown(.bpm(9))), Int?.none),
        (Suggestion(.slowDownBy, action: .slowDown(.bpm(9))), 0),
        (Suggestion(.hearItFirst), 90),
    ])
    func noShareWithoutASlowDownOrAFullSpeed(suggestion: Suggestion, fullSpeed: Int?) {
        // Act
        let share = suggestion.slowDownShare(ofFullSpeed: fullSpeed)

        // Assert
        #expect(share == nil)
    }
}
