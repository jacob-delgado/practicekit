import Audio
import AudioEngine
import PracticeVocabulary
import Testing

/// Where a count-in under way counts in again once the loop changes: a
/// run over the loop counts in to its start, so an edge moved in the
/// count-in is heard in the first pass; elsewhere it counts in again
/// from where the song stands.
@MainActor
struct LoopChangedCountingInTests {
    private static let sampleRate = 44_100.0

    /// Two seconds of silence, offline, looping its second half, its
    /// song counted in from `seconds`.
    private static func countingIn(fromSeconds seconds: Double) throws -> PracticePlayer {
        let silence = [Float](repeating: 0, count: Int(2 * sampleRate))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: sampleRate)
        }
        let player = try PracticePlayer(stems: stems, output: .offline)
        player.loop = 44_100..<66_150
        player.play(fromSeconds: seconds, countingIn: countIn)
        return player
    }

    /// Two clicks counting the song in.
    private static let countIn = CountIn(
        clicks: 2, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 11_025)

    @Test func countedInToTheLoopsStartItCountsInToItsNewStart() throws {
        // Arrange: counting in to the loop's start, a second in
        let player = try Self.countingIn(fromSeconds: 1)

        // Act: the start moved half a second earlier
        let countedInTo = player.frameCountedInTo(onceTheLoopIs: 22_050..<66_150)

        // Assert
        #expect(countedInTo == 22_050)
    }

    @Test func countedInToTheLoopsStartItCountsInAgainThereOnceTheLoopIsCleared() throws {
        // Arrange
        let player = try Self.countingIn(fromSeconds: 1)

        // Act
        let countedInTo = player.frameCountedInTo(onceTheLoopIs: nil)

        // Assert
        #expect(countedInTo == 44_100)
    }

    @Test func countedInElsewhereItCountsInAgainWhereItStands() throws {
        // Arrange: counting in to half a second, before the loop
        let player = try Self.countingIn(fromSeconds: 0.5)

        // Act: the loop's start moved a quarter second earlier
        let countedInTo = player.frameCountedInTo(onceTheLoopIs: 33_075..<66_150)

        // Assert
        #expect(countedInTo == 22_050)
    }

    @Test func playingWithoutACountInCountsInToNothing() throws {
        // Arrange
        let player = try Self.countingIn(fromSeconds: 1)
        player.play(fromSeconds: 1)

        // Act
        let countedInTo = player.frameCountedInTo(onceTheLoopIs: 22_050..<66_150)

        // Assert
        #expect(countedInTo == nil)
    }

    /// Counted in again to a new loop's start, to its frame, a second
    /// change of the loop in that count-in counts in to the newer start:
    /// the first change's frame, 61,739, is one a round trip through
    /// seconds would bring back a frame early, counted in to where the
    /// song stands.
    @Test func movedTwiceInTheCountInItCountsInToTheNewerStart() throws {
        // Arrange: the start moved to 61,739 in the count-in, counted in
        // again there
        let player = try Self.countingIn(fromSeconds: 1)
        let moved = 61_739..<66_150
        let countedInTo = try #require(player.frameCountedInTo(onceTheLoopIs: moved))
        player.loop = moved
        player.play(fromFrame: countedInTo, countingIn: Self.countIn)

        // Act: moved again, to 1.2 seconds
        let countedInAgain = player.frameCountedInTo(onceTheLoopIs: 52_920..<66_150)

        // Assert
        #expect(countedInAgain == 52_920)
    }
}
