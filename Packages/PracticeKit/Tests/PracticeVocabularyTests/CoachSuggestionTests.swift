import PracticeVocabulary
import Testing

struct CoachSuggestionTests {
    /// Every suggestion that has shipped, by the id the journal keeps. The
    /// list may only grow: a suggestion taken is read back by its id.
    private static let shipped = [
        "slowDownBy", "slowDownUntilClean", "smallerLoop", "justTheHardPart", "hearItFirst",
        "findWhatBreaks", "leastPressure", "dropYourShoulders", "slowDown", "stopForPain",
    ]

    @Test func noSuggestionThatShippedIsDropped() {
        // Act
        let ids = Set(CoachSuggestion.allCases.map(\.rawValue))

        // Assert
        #expect(Set(Self.shipped).isSubset(of: ids))
    }

    @Test(arguments: CoachSuggestion.allCases)
    func aSuggestionSlowsDownWhenItsWordsSaySo(_ suggestion: CoachSuggestion) {
        // Act
        let words = suggestion.words(slowingDownBy: .bpm(8))

        // Assert
        #expect(suggestion.isSlowingDown == words.hasPrefix("Slow down"))
    }

    /// In BPM where the song's tempo is known, else as a share of its
    /// full speed, the app's own unit, never a BPM guessed from a typical
    /// song.
    @Test(
        arguments: [
            (SlowDown.bpm(8), "Slow down 8 BPM."), (.shareOfFullSpeed(0.1), "Slow down 10%."),
            (nil, "Slow down."),
        ] as [(SlowDown?, String)])
    func slowingDownSaysByHowMuchWhenItIsKnown(amount: SlowDown?, words: String) {
        // Act
        let said = CoachSuggestion.slowDownBy.words(slowingDownBy: amount)

        // Assert
        #expect(said == words)
    }
}
