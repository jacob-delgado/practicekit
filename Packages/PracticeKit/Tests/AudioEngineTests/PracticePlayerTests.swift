import Audio
import AudioEngine
import Foundation
import Library
import Testing

@MainActor
struct PracticePlayerTests {
    private static let sampleRate = 44_100.0

    private func player() throws -> PracticePlayer {
        let frames = Int(2 * Self.sampleRate)
        let tone = (0..<frames).map {
            Float(0.5 * sin(2 * .pi * 440 * Double($0) / Self.sampleRate))
        }
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [tone, tone], sampleRate: Self.sampleRate)
        }
        return try PracticePlayer(stems: stems, output: .offline)
    }

    @Test func playingThroughAVAudioEngineProducesSoundAndMovesThePosition() throws {
        // Arrange
        let player = try player()
        player.play()

        // Act
        let rendered = try player.renderOffline(frames: 8_192)

        // Assert
        #expect(rendered.channels.count == 2)
        #expect((rendered.channels[0].map(abs).max() ?? 0) > 0.05)
        #expect(player.position == 8_192)
    }

    /// The click played on while paused hands over to the song's own as
    /// it plays, in the same change of the controls, so the audio thread
    /// never sees it stop first.
    @Test func playEndsTheClickPlayedOnWhilePaused() throws {
        // Arrange
        let player = try player()
        player.previewsClick = true

        // Act
        player.play()

        // Assert
        #expect(!player.previewsClick)
    }

    @Test func playingToTheEndSaysSoUntilASeek() throws {
        // Arrange: the two-second song, played past its end
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 2 * 44_100 + 4_096)
        let ended = player.halt

        // Act: before the audio thread takes the seek up
        player.seek(toSeconds: 0)

        // Assert
        #expect(ended == .endOfSong)
        #expect(player.halt == nil)
    }

    @Test func stoppingAfterTheLoopsPassesSaysSoUntilASeek() throws {
        // Arrange: a half-second loop played its one pass
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        let stopped = player.halt

        // Act: before the audio thread takes the seek up
        player.seek(toSeconds: 0)

        // Assert
        #expect(stopped == .passesDone)
        #expect(player.halt == nil)
    }

    @Test func playingFromTheLoopsStartAfterItsPassesPlaysThemAgain() throws {
        // Arrange: a half-second loop played its one pass, then paused
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        player.pause()

        // Act: Play from the loop's start
        player.seek(toSeconds: 0)
        player.play()
        let rendered = try player.renderOffline(frames: 8_192)

        // Assert: it sounds and moves
        #expect((rendered.channels[0].map(abs).max() ?? 0) > 0.05)
        #expect(player.position > 0)
        #expect(player.halt == nil)

        // Act: on past the pass
        _ = try player.renderOffline(frames: 22_050)

        // Assert: it stops after the pass again
        #expect(player.halt == .passesDone)
    }

    @Test func playingSaysNoHalt() throws {
        // Arrange
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 2

        // Act: into the loop's second time
        player.play()
        _ = try player.renderOffline(frames: 30_000)

        // Assert
        #expect(player.halt == nil)
    }

    @Test func aHaltOutlastsAPause() throws {
        // Arrange: the two-second song, played past its end
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 2 * 44_100 + 4_096)

        // Act
        player.pause()
        _ = try player.renderOffline(frames: 4_096)

        // Assert
        #expect(player.halt == .endOfSong)
    }

    @Test func moreTimesThanTheLoopPlayedLetItPlayOn() throws {
        // Arrange: a half-second loop played its one pass
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        let stopped = player.halt

        // Act: once the audio thread takes the new number up
        player.stopAfterPasses = 3
        _ = try player.renderOffline(frames: 1_024)

        // Assert
        #expect(stopped == .passesDone)
        #expect(player.halt == nil)
    }

    @Test func aNewLoopPlaysOnAfterTheOldOnesPasses() throws {
        // Arrange: a half-second loop played its one pass
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)

        // Act: once the audio thread takes the new loop up
        player.loop = 22_050..<44_100
        _ = try player.renderOffline(frames: 1_024)

        // Assert
        #expect(player.halt == nil)
    }

    @Test func aNewLoopLeavesTheSongsEnd() throws {
        // Arrange: the two-second song, played past its end
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 2 * 44_100 + 4_096)

        // Act: once the audio thread takes the new loop up
        player.loop = 0..<22_050
        _ = try player.renderOffline(frames: 1_024)

        // Assert
        #expect(player.halt == .endOfSong)
    }

    @Test func pausingFadesTheSoundOutAndStopsThePosition() throws {
        // Arrange
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 4_096)
        player.pause()

        // Act
        let rendered = try player.renderOffline(frames: 4_096)
        let paused = player.position
        _ = try player.renderOffline(frames: 4_096)

        // Assert: silent once faded out, and the position played through
        // the fade, then held
        let faded = Int(PracticeRenderer.fadeSeconds * 44_100)
        #expect(rendered.channels[0].dropFirst(faded).allSatisfy { $0 == 0 })
        #expect(paused == 4_096 + faded)
        #expect(player.position == paused)
    }

    @Test func seekingMovesThePositionBeforeTheNextBlock() throws {
        // Arrange
        let player = try player()
        player.play()

        // Act
        player.seek(toSeconds: 1)
        _ = try player.renderOffline(frames: 1_024)

        // Assert
        #expect(player.position == 44_100 + 1_024)
    }

    @Test func aSeekWhilePausedShowsAtOnce() throws {
        // Arrange: paused a little way in, so no block takes the seek up.
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 4_096)
        player.pause()

        // Act
        player.seek(toSeconds: 1)

        // Assert
        #expect(player.position == 44_100)
    }

    @Test func theSpeedSetsHowFastTheSongAdvances() throws {
        // Arrange
        let player = try player()
        player.speed = 0.75
        player.play()

        // Act
        _ = try player.renderOffline(frames: 4_096)

        // Assert
        #expect(player.position == 3_072)
    }

    @Test func theSongVolumeScalesTheWholeSong() throws {
        // Arrange: the same song at full and at half volume
        let full = try player()
        let half = try player()
        half.volume = 0.5
        full.play()
        half.play()

        // Act: well past the stretcher's start-up
        _ = try full.renderOffline(frames: 16_384)
        _ = try half.renderOffline(frames: 16_384)
        let loud = try full.renderOffline(frames: 8_192).channels[0].map(abs).max() ?? 0
        let quiet = try half.renderOffline(frames: 8_192).channels[0].map(abs).max() ?? 0

        // Assert
        #expect(loud > 0.05)
        #expect(abs(quiet / loud - 0.5) < 0.02)
    }

    @Test(arguments: [0, -1, 5, Double.nan, .infinity])
    func aSpeedOutsideWhatThePlayerCanDoIsKeptWithinIt(asked: Double) throws {
        // Arrange: as from a hand-edited or restored practice.json
        let player = try player()
        player.play()

        // Act
        player.speed = asked
        _ = try player.renderOffline(frames: 4_096)

        // Assert
        #expect(PracticePlayer.speedRange.contains(player.speed))
    }

    @Test func aTakeListIsLetGoOnceTheAudioThreadHasMovedPastIt() throws {
        // Arrange: a list played from, then a second taken in its place
        let player = try player()
        player.play()
        var first: TakeList? = TakeList([])
        weak var handedFirst = first
        player.use(try #require(first))
        first = nil
        _ = try player.renderOffline(frames: 512)
        let second = TakeList([])
        player.use(second)
        _ = try player.renderOffline(frames: 512)

        // Act
        player.use(TakeList([]))

        // Assert
        #expect(handedFirst == nil)
    }

    @Test func aLoopTooShortForItsClicksIsLengthened() throws {
        // Arrange: the two-second song, 88,200 frames
        let player = try player()
        let shortest = PracticePlayer.shortestLoop

        // Act
        player.loop = 100..<110
        let early = player.loop
        player.loop = 88_190..<88_200
        let atTheEnd = player.loop

        // Assert: as long as it must be, ending where the song does at the end
        #expect(early == 100..<100 + shortest)
        #expect(atTheEnd == 88_200 - shortest..<88_200)
    }

    @Test func countingInHoldsThePositionWhereTheSongStartsUntilItPlays() throws {
        // Arrange: half a second in, the song a quarter second away
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 22_050)
        let countIn = CountIn(
            clicks: 2, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 11_025)

        // Act: back to a second in, counted in
        player.play(fromSeconds: 1, countingIn: countIn)
        _ = try player.renderOffline(frames: 8_192)
        let counting = player.position
        _ = try player.renderOffline(frames: 8_192)

        // Assert
        #expect(counting == 44_100)
        #expect(player.position > 44_100)
    }

    @Test func countingInSaysSoUntilTheSongIsHeard() throws {
        // Arrange: a second in, the song a quarter second after the first click
        let player = try player()
        let countIn = CountIn(
            clicks: 2, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 11_025)

        // Act
        player.play(fromSeconds: 1, countingIn: countIn)
        let asked = player.isCountingIn
        _ = try player.renderOffline(frames: 8_192)
        let counting = player.isCountingIn
        _ = try player.renderOffline(frames: 8_192)

        // Assert
        #expect(asked)
        #expect(counting)
        #expect(!player.isCountingIn)
    }

    @Test func movingTheSongInTheCountInPlaysItUncounted() throws {
        // Arrange
        let player = try player()
        let countIn = CountIn(
            clicks: 2, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 11_025)
        player.play(fromSeconds: 1, countingIn: countIn)
        _ = try player.renderOffline(frames: 512)

        // Act
        player.seek(toSeconds: 0.5)

        // Assert
        #expect(!player.isCountingIn)
    }

    @Test func pausedInTheCountInIsntCountingIn() throws {
        // Arrange
        let player = try player()
        let countIn = CountIn(
            clicks: 2, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 11_025)
        player.play(fromSeconds: 1, countingIn: countIn)
        _ = try player.renderOffline(frames: 512)

        // Act
        player.pause()

        // Assert
        #expect(!player.isCountingIn)
    }
}
