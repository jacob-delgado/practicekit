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
        #expect(loop.from == "from the bar before")
    }

    @Test(arguments: [0.0, 1.5])
    func aPartWithinABarOfTheStartIsLoopedFromTheStart(start: Double) {
        // Act
        let loop = PartLoop(over: Self.part(start...12), barSeconds: 2, songSeconds: 180)

        // Assert
        #expect(loop.seconds == 0...14)
        #expect(loop.startsAtTheSongsStart)
        #expect(loop.from == "from the start")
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
