import PracticeVocabulary
import Testing

/// How Settings keeps the guitar's input: its raw value.
struct InputChannelTests {
    @Test(arguments: [
        (InputChannel.single(0), "1"), (.single(1), "2"), (.stereoPair, "1+2"),
    ])
    func anInputIsKeptAsItsNumbers(input: InputChannel, kept: String) {
        // Act
        let read = InputChannel(rawValue: input.rawValue)

        // Assert
        #expect(input.rawValue == kept)
        #expect(read == input)
    }

    @Test(arguments: ["", "0", "-1", "one", "1+3"])
    func aValueNamingNoInputIsNone(kept: String) {
        // Act
        let read = InputChannel(rawValue: kept)

        // Assert
        #expect(read == nil)
    }
}
