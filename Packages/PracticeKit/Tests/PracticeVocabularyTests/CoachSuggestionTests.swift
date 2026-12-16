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
        let words = suggestion.words(slowDownBPM: 8)

        // Assert
        #expect(suggestion.isSlowingDown == words.hasPrefix("Slow down"))
    }

    @Test(arguments: [(8, "Slow down 8 BPM."), (nil, "Slow down.")] as [(Int?, String)])
    func slowingDownSaysByHowMuchWhenItIsKnown(amount: Int?, words: String) {
        // Act
        let said = CoachSuggestion.slowDownBy.words(slowDownBPM: amount)

        // Assert
        #expect(said == words)
    }
}
