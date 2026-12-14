import Practice
import Testing

/// The loop over a part: a bar either side, within the song.
struct PartLoopTests {
    private static func part(_ seconds: ClosedRange<Double>) -> SongFocus.Part {
        SongFocus.Part(id: "chorus", name: "Chorus", seconds: seconds)
    }

    @Test func aPartIsLoopedFromTheBarBeforeToTheBarAfter() {
        // Act
        let loop = PartLoop(over: Self.part(20...40), barSeconds: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 18...42)
        #expect(loop.comesIn == .fromTheBarBefore)
        #expect(loop.comesInSaid == "from the bar before")
    }

    @Test func aPartExactlyABarInComesInFromTheBarBefore() {
        // Act
        let loop = PartLoop(over: Self.part(2...12), barSeconds: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 0...14)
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

    @Test func aPartAtTheSongsStartComesInFromTheStart() {
        // Act
        let loop = PartLoop(over: Self.part(0...12), barSeconds: 2, songSeconds: 180)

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
