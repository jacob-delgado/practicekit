import Practice
import Testing

/// The loop over a part: a bar either side, within the song.
struct PartLoopTests {
    private static func part(_ seconds: ClosedRange<Double>) -> SongFocus.Part {
        SongFocus.Part(id: .chorus, name: "Chorus", seconds: seconds)
    }

    @Test func aPartIsLoopedFromTheBarBeforeToTheBarAfter() {
        // Act
        let loop = PartLoop(over: Self.part(20...40), barSeconds: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 18...42)
        #expect(loop.comesIn == .fromTheBarBefore)
        #expect(loop.comesInSaid == "from the bar before")
    }

    @Test func theBarBeforeAndTheBarAfterAreEachAsLongAsTheyLast() {
        // Act: where the band slows into the part, two seconds a bar
        // before it and three after
        let loop = PartLoop(
            over: Self.part(20...40), barBefore: 2, barAfter: 3, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 18...43)
        #expect(loop.comesIn == .fromTheBarBefore)
    }

    @Test func aPartExactlyABarInComesInFromTheBarBefore() {
        // Act
        let loop = PartLoop(over: Self.part(2...12), barSeconds: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 0...14)
        #expect(loop.comesIn == .fromTheBarBefore)
    }

    /// The bar before measured from the beats found, a hair longer than
    /// the song's tempo makes it, as each beat falls on the beat finder's
    /// grain: a part a bar in still has its whole bar before it.
    @Test func aPartABarInByTheBeatsFoundComesInFromTheBarBefore() {
        // Act
        let loop = PartLoop(
            over: Self.part(2...12), barBefore: 2.006, barAfter: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds.lowerBound == 0)
        #expect(loop.comesIn == .fromTheBarBefore)
    }

    @Test func aPartLessThanABarInComesInFromTheSongsStart() {
        // Act
        let loop = PartLoop(over: Self.part(1.5...12), barSeconds: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 0...14)
        #expect(loop.comesIn == .fromTheSongsStart)
        #expect(loop.comesInSaid == "from the song's start")
    }

    @Test(arguments: [0.0, 0.005])
    func aPartAtTheSongsStartComesInFromTheStart(start: Double) {
        // Act: at 0:00, or a few milliseconds in, as a start found or read
        // back from a file can be
        let loop = PartLoop(over: Self.part(start...12), barSeconds: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 0...14)
        #expect(loop.comesIn == .atTheSongsStart)
        #expect(loop.comesInSaid == "from the start")
    }

    @Test func aPartPastTheSongsEndLoopsNothingPastIt() {
        // Act: a part marked past a song made shorter since
        let loop = PartLoop(over: Self.part(200...220), barSeconds: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 198...198)
    }

    @Test func theLastPartsLoopEndsWithTheSong() {
        // Act
        let loop = PartLoop(over: Self.part(170...179), barSeconds: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 168...180)
    }

    @Test(arguments: [nil, 0.0])
    func aSongOfUnknownLengthKeepsTheBarAfter(songSeconds: Double?) {
        // Act
        let loop = PartLoop(over: Self.part(170...179), barSeconds: 2, songSeconds: songSeconds)

        // Assert
        #expect(loop.seconds == 168...181)
    }
}
