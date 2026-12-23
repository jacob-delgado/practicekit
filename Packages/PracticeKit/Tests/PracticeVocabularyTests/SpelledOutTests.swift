import PracticeVocabulary
import Testing

/// A count said in words, as a sentence says it.
struct SpelledOutTests {
    @Test(arguments: [(1, "one"), (4, "four"), (21, "twenty-one")])
    func aCountIsSaidInWords(count: Int, words: String) {
        // Act
        let said = count.spelledOut

        // Assert
        #expect(said == words)
    }
}
