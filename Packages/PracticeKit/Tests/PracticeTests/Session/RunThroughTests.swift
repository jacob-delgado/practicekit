import Practice
import Testing

/// A review's run through its song: rated Clean or Miss, then for a miss
/// whether it kept going, then where it slipped.
struct RunThroughTests {
    private static let verse = SongFocus.Part(id: "verse", name: "Verse", seconds: 0...20)
    private static let bridge = SongFocus.Part(id: "bridge", name: "Bridge", seconds: 40...60)

    @Test func aCleanRunIsRatedAtOnce() throws {
        // Arrange
        var runThrough = RunThrough()

        // Act
        try runThrough.mark(.clean)

        // Assert
        #expect(runThrough.phase == .rated(.clean, slippedIn: nil))
        #expect(!runThrough.isAsking)
    }

    @Test func aMissAsksWhetherItKeptGoing() throws {
        // Arrange
        var runThrough = RunThrough()

        // Act
        try runThrough.mark(.miss)

        // Assert
        #expect(runThrough.phase == .askingIfItKeptGoing)
        #expect(runThrough.isAsking)
    }

    @Test(arguments: [RunThrough.Miss.keptGoing, .stopped])
    func howItEndedThenAsksWhereItSlipped(miss: RunThrough.Miss) throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss)

        // Act
        try runThrough.answer(miss, over: .song(parts: [Self.verse, Self.bridge]))

        // Assert
        #expect(
            runThrough.phase == .askingWhereItSlipped(miss, among: [Self.verse, Self.bridge]))
    }

    @Test func aSongWithNoPartsIsRatedOnceItSaysHowItEnded() throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss)

        // Act
        try runThrough.answer(.stopped, over: .song(parts: []))

        // Assert
        #expect(runThrough.phase == .rated(.stopped, slippedIn: nil))
    }

    @Test func aRunThroughOnePartSlippedInIt() throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss)

        // Act
        try runThrough.answer(.keptGoing, over: .part(Self.bridge))

        // Assert
        #expect(runThrough.phase == .rated(.keptGoing, slippedIn: Self.bridge))
    }

    @Test func aWholeSongWithOnePartMarkedStillAsksWhereItSlipped() throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss)

        // Act
        try runThrough.answer(.stopped, over: .song(parts: [Self.verse]))

        // Assert: the slip may have been outside it
        #expect(runThrough.phase == .askingWhereItSlipped(.stopped, among: [Self.verse]))
    }

    @Test(arguments: [bridge, nil])
    func whereItSlippedRatesIt(part: SongFocus.Part?) throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss)
        try runThrough.answer(.keptGoing, over: .song(parts: [Self.verse, Self.bridge]))

        // Act: a part, or skipped
        try runThrough.slipped(in: part)

        // Assert
        #expect(runThrough.phase == .rated(.keptGoing, slippedIn: part))
        #expect(runThrough.ending == .keptGoing)
    }

    @Test func onlyTheFirstRunIsRated() throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.clean)

        // Act & Assert: later runs are reps, not the run through
        #expect(throws: RunThrough.Failure.alreadyRated) { try runThrough.mark(.miss) }
        #expect(runThrough.phase == .rated(.clean, slippedIn: nil))
    }

    @Test func anAnswerNotAskedForIsRefused() {
        // Arrange
        var runThrough = RunThrough()

        // Act & Assert
        #expect(throws: RunThrough.Failure.notAsked) {
            try runThrough.answer(.keptGoing, over: .song(parts: []))
        }
        #expect(throws: RunThrough.Failure.notAsked) { try runThrough.slipped(in: nil) }
        #expect(runThrough.phase == .awaitingRun)
    }

    @Test func aPartNotAmongTheSongsIsRefused() throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss)
        try runThrough.answer(.keptGoing, over: .song(parts: [Self.verse, Self.bridge]))
        let chorus = SongFocus.Part(id: "chorus", name: "Chorus", seconds: 20...40)

        // Act & Assert
        #expect(throws: RunThrough.Failure.noSuchPart) { try runThrough.slipped(in: chorus) }
    }
}
