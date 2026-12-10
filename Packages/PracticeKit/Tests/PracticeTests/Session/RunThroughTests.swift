import Practice
import Testing

/// A review's run through its song: rated Clean or Miss, then for a miss
/// whether it kept going, then where it slipped.
struct RunThroughTests {
    private static let verse = SongFocus.Part(id: "verse", name: "Verse", seconds: 0...20)
    private static let bridge = SongFocus.Part(id: "bridge", name: "Bridge", seconds: 40...60)
    private static let wholeSong = over(.song(parts: []))

    /// A run over `span`, at no known full speed.
    private static func over(_ span: RunThrough.Span) -> RunThrough.Played {
        RunThrough.Played(span, atFullSpeed: nil)
    }

    @Test func aCleanRunIsRatedAtOnce() throws {
        // Arrange
        var runThrough = RunThrough()

        // Act
        try runThrough.mark(.clean, over: Self.wholeSong)

        // Assert
        #expect(runThrough.phase == .rated(.clean, slippedIn: nil))
        #expect(!runThrough.isAsking)
    }

    @Test func aMissAsksWhetherItKeptGoing() throws {
        // Arrange
        var runThrough = RunThrough()

        // Act
        try runThrough.mark(.miss, over: Self.wholeSong)

        // Assert
        #expect(runThrough.phase == .askingIfItKeptGoing)
        #expect(runThrough.isAsking)
    }

    @Test(arguments: [RunThrough.Miss.keptGoing, .stopped])
    func howItEndedThenAsksWhereItSlipped(miss: RunThrough.Miss) throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss, over: Self.over(.song(parts: [Self.verse, Self.bridge])))

        // Act
        try runThrough.answer(miss)

        // Assert
        #expect(
            runThrough.phase == .askingWhereItSlipped(miss, among: [Self.verse, Self.bridge]))
    }

    @Test func aSongWithNoPartsIsRatedOnceItSaysHowItEnded() throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss, over: Self.wholeSong)

        // Act
        try runThrough.answer(.stopped)

        // Assert
        #expect(runThrough.phase == .rated(.stopped, slippedIn: nil))
    }

    @Test func aMissIsAnsweredOverWhatTheRunPlayedAsItWasMarked() throws {
        // Arrange: the Bridge played, the song's full speed 92 then
        var runThrough = RunThrough()
        try runThrough.mark(.miss, over: RunThrough.Played(.part(Self.bridge), atFullSpeed: 92))

        // Act
        try runThrough.answer(.keptGoing)

        // Assert
        #expect(runThrough.phase == .rated(.keptGoing, slippedIn: Self.bridge))
        #expect(runThrough.played?.part == Self.bridge)
        #expect(runThrough.played?.fullSpeedBPM == 92)
    }

    @Test func aWholeSongWithOnePartMarkedStillAsksWhereItSlipped() throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss, over: Self.over(.song(parts: [Self.verse])))

        // Act
        try runThrough.answer(.stopped)

        // Assert: the slip may have been outside it
        #expect(runThrough.phase == .askingWhereItSlipped(.stopped, among: [Self.verse]))
    }

    @Test(arguments: [bridge, nil])
    func whereItSlippedRatesIt(part: SongFocus.Part?) throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss, over: Self.over(.song(parts: [Self.verse, Self.bridge])))
        try runThrough.answer(.keptGoing)

        // Act: a part, or skipped
        try runThrough.slipped(in: part)

        // Assert
        #expect(runThrough.phase == .rated(.keptGoing, slippedIn: part))
        #expect(runThrough.ending == .keptGoing)
    }

    @Test(arguments: [
        (RunThrough.Span.song(parts: []), RunThrough.Miss.stopped, true),
        (.part(bridge), .stopped, false), (.song(parts: []), .keptGoing, false),
    ])
    func onlyAStopOverTheWholeSongSaysItIsFading(
        span: RunThrough.Span, miss: RunThrough.Miss, isFading: Bool
    ) throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss, over: Self.over(span))

        // Act
        try runThrough.answer(miss)

        // Assert: one part stopping says nothing of the whole song
        #expect(runThrough.stoppedOverTheWholeSong == isFading)
    }

    @Test func onlyTheFirstRunIsRated() throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.clean, over: Self.wholeSong)

        // Act & Assert: later runs are reps, not the run through
        #expect(throws: RunThrough.Failure.alreadyRated) {
            try runThrough.mark(.miss, over: Self.wholeSong)
        }
        #expect(runThrough.phase == .rated(.clean, slippedIn: nil))
    }

    @Test func anAnswerNotAskedForIsRefused() {
        // Arrange
        var runThrough = RunThrough()

        // Act & Assert
        #expect(throws: RunThrough.Failure.notAsked) {
            try runThrough.answer(.keptGoing)
        }
        #expect(throws: RunThrough.Failure.notAsked) { try runThrough.slipped(in: nil) }
        #expect(runThrough.phase == .awaitingRun)
    }

    @Test func aPartNotAmongTheSongsIsRefused() throws {
        // Arrange
        var runThrough = RunThrough()
        try runThrough.mark(.miss, over: Self.over(.song(parts: [Self.verse, Self.bridge])))
        try runThrough.answer(.keptGoing)
        let chorus = SongFocus.Part(id: "chorus", name: "Chorus", seconds: 20...40)

        // Act & Assert
        #expect(throws: RunThrough.Failure.noSuchPart) { try runThrough.slipped(in: chorus) }
    }
}
