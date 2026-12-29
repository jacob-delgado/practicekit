import AVFoundation
import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

@MainActor
struct PracticePlayerTests {
    private static let sampleRate = 44_100.0

    private func player() throws -> PracticePlayer {
        try PracticePlayer(stems: Self.tone(), output: .offline)
    }

    /// Two seconds of an A in each stem.
    private static func tone() -> [Stem: AudioSamples] {
        let frames = Int(2 * sampleRate)
        let tone = (0..<frames).map {
            Float(0.5 * sin(2 * .pi * 440 * Double($0) / sampleRate))
        }
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [tone, tone], sampleRate: sampleRate)
        }
        return stems
    }

    /// `seconds` of silence in each stem.
    private static func silence(seconds: Double) -> [Stem: AudioSamples] {
        let silence = [Float](repeating: 0, count: Int(seconds * sampleRate))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: sampleRate)
        }
        return stems
    }

    /// Beats found to within a beat of a ten-second song's end, as the
    /// beat tracker finds them: every half second to 9, then one 0.6
    /// seconds on, the final hit landing late.
    private static let beatsToTheEnd = Array(stride(from: 0.0, through: 9.0, by: 0.5)) + [9.6]

    /// Past a song's last beat found, as at its end, its click goes on at
    /// the tempo of the last few beats, which one late final hit doesn't
    /// move: paused there, it counts in the next run-through from the
    /// top at the song's tempo.
    @Test func pastTheLastBeatFoundTheClickKeepsTheTempoOfTheLastFew() throws {
        // Arrange: paused at the song's end, past the last beat, the click
        // on
        let player = try PracticePlayer(stems: Self.silence(seconds: 10), output: .offline)
        _ = player.useBeats(atSeconds: Self.beatsToTheEnd)
        player.clickVolume = 1
        player.seek(toSeconds: 9.98)
        player.isClickPlayedOn = true

        // Act
        let rendered = try player.renderOffline(frames: Int(2 * Self.sampleRate))

        // Assert: a click every 0.5 seconds, the last four gaps' median,
        // not every 0.6 or 0.525
        let onsets = clickStarts(in: rendered.channels[0])
        let gaps = zip(onsets.dropFirst(), onsets).map { $0 - $1 }
        #expect(gaps.count >= 2)
        #expect(gaps.allSatisfy { abs($0 - 22_050) <= 2 })
    }

    /// The beat lights count the list the click plays, so past the last
    /// beat found they count on with it at the same tempo.
    @Test func theBeatsHandedBackCountOnAsTheClickPlaysPastTheLast() throws {
        // Arrange
        let player = try PracticePlayer(stems: Self.silence(seconds: 10), output: .offline)

        // Act
        let beats = player.useBeats(atSeconds: Self.beatsToTheEnd)

        // Assert: beat 19, the last found, at 423,360; 20 and 21 0.5
        // seconds apart after it, at 445,410 and 467,460
        #expect(beats.lastClick(atOrBefore: 445_409, grid: .asFound) == 19)
        #expect(beats.lastClick(atOrBefore: 445_410, grid: .asFound) == 20)
        #expect(beats.lastClick(atOrBefore: 467_460, grid: .asFound) == 21)
    }

    /// Play from the top over the click played on, on a song whose first
    /// beat is 1.5 seconds in: the song comes in at the top, and the
    /// click plays on over its opening until the song's first beat lands
    /// on it, so the beat lights count it until then, not only until the
    /// song comes in.
    @Test func playFromTheTopTheClickPlayedOnIsHeardUntilTheSongsFirstBeat() throws {
        // Arrange: paused near the end, the click played on for a second
        let player = try PracticePlayer(stems: Self.silence(seconds: 10), output: .offline)
        _ = player.useBeats(atSeconds: Array(stride(from: 1.5, through: 9.5, by: 0.5)))
        player.clickVolume = 1
        player.seek(toSeconds: 8)
        player.isClickPlayedOn = true
        _ = try player.renderOffline(frames: Int(Self.sampleRate))

        // Act: Play from the top, through the wait, until the song comes
        // in, then half a second on
        player.play(fromSeconds: 0)
        var blocks = 0
        while player.position == 0, blocks < 1_000 {
            _ = try player.renderOffline(frames: 512)
            blocks += 1
        }
        _ = try player.renderOffline(frames: Int(0.5 * Self.sampleRate))
        let inTheOpening = player.position

        // Assert: come in, before the first beat, the click still heard
        #expect(inTheOpening > 0)
        #expect(inTheOpening < Int(1.5 * Self.sampleRate))
        #expect(player.isClickPlayedOnHeard)

        // Act: on past the song's first beat
        _ = try player.renderOffline(frames: Int(1.5 * Self.sampleRate))

        // Assert: handed over
        #expect(!player.isClickPlayedOnHeard)
    }

    /// A run counted in two bars: the beat lights count the count-in's
    /// beats in their bar, as heard, the way the metronome lights its
    /// own; once the song is heard, its own beats.
    @Test func throughACountInTheLightsCountItsBeatsThenTheSongs() throws {
        // Arrange: a beat every half second; two bars of four counting in
        // the song from 2 seconds, a click every half second
        let player = try PracticePlayer(stems: Self.silence(seconds: 10), output: .offline)
        let beats = player.useBeats(atSeconds: Array(stride(from: 0, through: 9.5, by: 0.5)))
        let beat = Int(0.5 * Self.sampleRate)
        let countIn = CountIn(
            clicks: 8, firstClick: 0, spacing: Double(beat), beatsPerBar: 4,
            songStarts: 8 * beat)

        // Act: counted in, a quarter of a beat past each click
        player.play(fromSeconds: 2, countingIn: countIn)
        var counted: [Int?] = []
        for _ in 0..<8 {
            _ = try player.renderOffline(frames: beat / 4)
            counted.append(player.countInBeatHeard)
            _ = try player.renderOffline(frames: beat - beat / 4)
        }

        // Assert: each bar's beats in turn
        #expect(counted == [0, 1, 2, 3, 0, 1, 2, 3])

        // Act: a quarter of a beat into the song
        _ = try player.renderOffline(frames: beat / 4)

        // Assert: the song's own beat at 2 seconds, its fifth
        #expect(player.countInBeatHeard == nil)
        #expect(beats.lastClick(atOrBefore: player.position, grid: .asFound) == 4)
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
        player.isClickPlayedOn = true

        // Act
        player.play()

        // Assert
        #expect(!player.isClickPlayedOn)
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
        // Arrange: as a caller that didn't keep it within might ask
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
        weak let handedFirst = first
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

    @Test func aLoopIsKnownAsItWillPlayBeforeItIsHandedOver() throws {
        // Arrange: the two-second song, 88,200 frames
        let player = try player()

        // Act
        let playable = player.playable(88_190..<88_200)

        // Assert: lengthened as the loop would be, and not handed over
        #expect(playable == 88_200 - PracticePlayer.shortestLoop..<88_200)
        #expect(player.loop == nil)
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

    /// A change of sound device stops the engine, which then takes up no
    /// seek and plays nothing: a Play counted in, its seek not yet taken
    /// up or its count-in under way, isn't counting in.
    @Test(arguments: [0, 8_192])
    func anEngineStoppedCountsNothingIn(framesPlayedFirst: Int) throws {
        // Arrange: counted in from a second in, `framesPlayedFirst` played
        let engine = AVAudioEngine()
        let player = try PracticePlayer(stems: Self.tone(), engine: engine)
        let countIn = CountIn(
            clicks: 2, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 11_025)
        player.play(fromSeconds: 1, countingIn: countIn)
        if framesPlayedFirst > 0 { _ = try player.renderOffline(frames: framesPlayedFirst) }
        let countingInBefore = player.isCountingIn

        // Act: the engine stops itself, as a change of sound device stops it
        engine.stop()

        // Assert
        #expect(countingInBefore)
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
