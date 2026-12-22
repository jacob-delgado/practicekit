import Practice
import Testing

/// What a step's cold run asks for.
struct ColdRunPromptTests {
    private static let chorus = SongFocus.Part(id: .chorus, name: "Chorus", seconds: 30...45)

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
        let chorus = SongFocus.Part(id: .chorus, name: "Chorus", seconds: seconds)
        let loop = PartLoop(over: chorus, barSeconds: 2, songSeconds: 180)

        // Act
        let prompt = ColdRunPrompt.toPractice(song: "Song Parts", over: loop, leftOff: nil)

        // Assert
        #expect(
            prompt == "Cold run first: before practicing the Chorus of Song Parts, play it once, "
                + "\(comesIn). A miss is normal: it shows what to work on today.")
    }

    @Test func aColdRunOfTheWholeSongAsksForWhereItWasLeftOff() {
        // Act
        let prompt = ColdRunPrompt.toPractice(
            song: "Harbor Road", over: nil, leftOff: LeftOff(bpm: 72, source: .heldLately))

        // Assert
        #expect(
            prompt == "Cold run first: play Harbor Road once, before practicing it. Play it at "
                + "72 BPM, where you left off. A miss is normal: it shows what to work on today.")
    }

    /// What was played of a 3-minute song since the last run: `parts`,
    /// in seconds, over `stretch`.
    private static func played(
        _ parts: [ClosedRange<Double>], over stretch: PlayedStretch = .wholeSong
    ) -> PlayedSinceLastRun {
        var played = PlayedSinceLastRun(songSeconds: 180, leeway: 2)
        for part in parts {
            played.played(
                from: part.lowerBound, to: part.upperBound, over: stretch,
                sounding: PlayedSound(tempoBPM: 120, guitarHeard: false))
        }
        return played
    }

    /// Counted in past the song's first quarter, as a click in the
    /// count-in counts it in again from there, a run can't cover the three
    /// quarters a clean run of the whole song needs: it says so as it
    /// counts in, before the person plays on for a clean run that won't
    /// count as one. So it is with a little of the song played since the
    /// last run, with only what the run plays again, or with a loop.
    @Test(arguments: [
        (90.0, [], "1:30"), (46.5, [], "0:46"), (90.0, [0.0...30.0], "1:30"),
        (90.0, [100.0...170.0], "1:30"),
    ])
    func aRunCountedInPastTheFirstQuarterSaysACleanRunWontCount(
        from start: Double, after parts: [ClosedRange<Double>], said clock: String
    ) {
        // Arrange
        let played = Self.played(parts)

        // Act
        let said = ColdRunPrompt.notTheWholeSong(from: start, after: played)

        // Assert
        #expect(
            said == "From \(clock) a clean run won't count as the whole song. Go back to the "
                + "start to count in from the top.")
    }

    @Test func aLoopPlayedBeforeTheRunLeavesItSaid() {
        // Arrange
        let played = Self.played(
            [0.0...60.0], over: .loop(LoopedPassage(seconds: 0...60, leeway: 2)))

        // Act
        let said = ColdRunPrompt.notTheWholeSong(from: 90, after: played)

        // Assert
        #expect(said != nil)
    }

    /// Within the first quarter, or later where the song played before
    /// the run with no loop makes up the rest (the first minute played to
    /// check the sound, then the run counted in from 1:30: a clean run
    /// covers 2:30 of 3:00), a clean run can count: nothing is said.
    @Test(arguments: [(0.0, []), (45.0, []), (90.0, [0.0...60.0]), (90.0, [0.0...45.0])])
    func aRunThatCanCountAsTheWholeSongSaysNothing(
        from start: Double, after parts: [ClosedRange<Double>]
    ) {
        // Arrange
        let played = Self.played(parts)

        // Act
        let said = ColdRunPrompt.notTheWholeSong(from: start, after: played)

        // Assert
        #expect(said == nil)
    }

    /// After a break, where it was left off is no longer true: it asks for
    /// the last tempo held, and says why.
    @Test func aColdRunAfterABreakAsksForTheLastTempoHeld() {
        // Act
        let prompt = ColdRunPrompt.toPractice(
            song: "Harbor Road", over: nil, leftOff: LeftOff(bpm: 80, source: .heldBeforeABreak))

        // Assert
        #expect(
            prompt == "Cold run first: play Harbor Road once, before practicing it. It's been a "
                + "while: try it at 80 BPM, the last tempo you held. A miss is normal: it shows "
                + "what to work on today.")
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
