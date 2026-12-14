import Practice
import Testing

/// What a step's cold run asks for.
struct ColdRunPromptTests {
    private static let chorus = SongFocus.Part(id: "chorus", name: "Chorus", seconds: 30...45)

    /// A part's cold run comes into it where its loop starts, as the
    /// part's first run does.
    @Test(arguments: [
        (30.0...45.0, "from the bar before"), (1.0...12.0, "from the song's start"),
        (0.0...12.0, "from the start"),
    ])
    func aColdRunOfAPartNamesThePartAndWhereToComeIn(
        seconds: ClosedRange<Double>, comesIn: String
    ) {
        // Arrange
        let chorus = SongFocus.Part(id: "chorus", name: "Chorus", seconds: seconds)
        let loop = PartLoop(over: chorus, barSeconds: 2, songSeconds: 180)

        // Act
        let prompt = ColdRunPrompt.toPractice(song: "Song Parts", over: loop, leftOffBPM: nil)

        // Assert
        #expect(
            prompt == "Cold run first: before practicing the Chorus of Song Parts, play it once, "
                + "\(comesIn). A miss is normal: it shows what to work on today.")
    }

    @Test func aColdRunOfTheWholeSongAsksForWhereItWasLeftOff() {
        // Act
        let prompt = ColdRunPrompt.toPractice(song: "Harbor Road", over: nil, leftOffBPM: 72)

        // Assert
        #expect(
            prompt == "Cold run first: play Harbor Road once, before practicing it. Play it at "
                + "72 BPM, where you left off. A miss is normal: it shows what to work on today.")
    }

    @Test func aColdRunThatCanCountLeavesTheRestToItsSetUp() {
        // Act
        let prompt = ColdRunPrompt.toCount(song: "Harbor Road", over: nil)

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
