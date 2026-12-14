import Practice
import Testing

/// What a step's cold run asks for.
struct ColdRunPromptTests {
    private static let chorus = SongFocus.Part(id: "chorus", name: "Chorus", seconds: 30...45)

    @Test func aColdRunOfAPartNamesThePart() {
        // Act
        let prompt = ColdRunPrompt.toPractice(
            song: "Song Parts", part: Self.chorus, leftOffBPM: nil)

        // Assert
        #expect(
            prompt == "Cold run first: play the Chorus of Song Parts once, before practicing it. "
                + "A miss is normal: it shows what to work on today.")
    }

    @Test func aColdRunOfTheWholeSongAsksForWhereItWasLeftOff() {
        // Act
        let prompt = ColdRunPrompt.toPractice(song: "Harbor Road", part: nil, leftOffBPM: 72)

        // Assert
        #expect(
            prompt == "Cold run first: play Harbor Road once, before practicing it. Play it at "
                + "72 BPM, where you left off. A miss is normal: it shows what to work on today.")
    }

    @Test func aColdRunThatCanCountLeavesTheRestToItsSetUp() {
        // Act
        let prompt = ColdRunPrompt.toCount(song: "Harbor Road", part: nil)

        // Assert
        #expect(prompt == "Cold run first: play Harbor Road once, before practicing it.")
    }

    /// Losing your place in the whole song, the next section comes
    /// round; in a part's loop, only the part does.
    @Test(arguments: [
        (nil, "come back in at the next verse or chorus"),
        (chorus, "come back in at the next line of the Chorus"),
    ])
    func aColdRunSaysWhereToComeBackInOnLosingYourPlace(
        part: SongFocus.Part?, comeBackIn: String
    ) {
        // Act
        let said = ColdRunPrompt.lostYourPlace(over: part)

        // Assert
        #expect(said == "Lost your place? Keep going: \(comeBackIn), then mark it a miss.")
    }
}
