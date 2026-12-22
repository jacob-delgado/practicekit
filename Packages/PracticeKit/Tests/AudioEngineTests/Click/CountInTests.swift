import Audio
import AudioEngine
import Foundation
import Library
import Metronome
import PracticeVocabulary
import Testing

/// A count-in before the song, played in the song's own callback: its
/// clicks and the song's first frame land on the output frames planned.
struct CountInTests {
    private static let rate = 44_100.0
    private static let block = 512

    /// A renderer over two seconds of a 440 Hz tone at 0.5 on the drums,
    /// or of silence.
    private static func renderer(tone: Bool) throws -> PracticeRenderer {
        let frames = Int(2 * rate)
        let sound = (0..<frames).map {
            tone ? Float(0.5 * sin(2 * .pi * 440 * Double($0) / rate)) : 0
        }
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            let samples = stem == .drums ? sound : [Float](repeating: 0, count: frames)
            stems[stem] = AudioSamples(channels: [samples, samples], sampleRate: rate)
        }
        return try PracticeRenderer(stems: stems)
    }

    /// The left channel of `blocks` blocks under `control`.
    private static func render(
        _ renderer: PracticeRenderer, _ control: PlaybackControl, blocks: Int
    ) -> [Float] {
        var left = [Float](repeating: 0, count: block)
        var right = [Float](repeating: 0, count: block)
        var output: [Float] = []
        for _ in 0..<blocks {
            left.withUnsafeMutableBufferPointer { leftOut in
                right.withUnsafeMutableBufferPointer { rightOut in
                    renderer.render(
                        control, into: StereoDestination(left: leftOut, right: rightOut))
                }
            }
            output += left
        }
        return output
    }

    /// How many frames into a click its sound begins.
    private static func soundStart(accented: Bool) -> Int {
        ClickSounds(sampleRate: rate).samples(of: .click, accented: accented)
            .firstIndex { $0 != 0 } ?? 0
    }

    /// Playing from song frame `frame` after `countIn`.
    private static func playing(from frame: Int = 0, after countIn: CountIn) -> PlaybackControl {
        var control = PlaybackControl()
        control.isPlaying = true
        control.seek = SeekRequest(frame: frame, generation: 1, countIn: countIn)
        return control
    }

    @Test func itsClicksLandOnTheFramesPlanned() throws {
        // Arrange
        let renderer = try Self.renderer(tone: false)
        let countIn = CountIn(
            clicks: 4, firstClick: 100, spacing: 11_025.5, beatsPerBar: 4, songStarts: 50_000)

        // Act
        let output = Self.render(renderer, Self.playing(after: countIn), blocks: 100)

        // Assert: each to the frame, the spacing kept without drift
        let planned = [100, 11_126, 22_151, 33_177]
        let sounding = zip(planned, [true, false, false, false]).map { frame, accented in
            frame + Self.soundStart(accented: accented)
        }
        #expect(clickStarts(in: output) == sounding)
    }

    @Test func eachBarsFirstClickIsAccented() throws {
        // Arrange
        let renderer = try Self.renderer(tone: false)
        let countIn = CountIn(
            clicks: 8, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 45_000)

        // Act
        let output = Self.render(renderer, Self.playing(after: countIn), blocks: 90)

        // Assert
        let peaks = clickStarts(in: output).map { start in
            output[start..<min(start + 1_000, output.count)].map(abs).max() ?? 0
        }
        let loudest = peaks.max() ?? 0
        #expect(
            peaks.map { $0 > loudest * 0.85 } == [
                true, false, false, false, true, false, false, false,
            ])
    }

    @Test func theSongStartsAsTheCountInEnds() throws {
        // Arrange: a frame where the tone is near its peak
        let renderer = try Self.renderer(tone: true)
        let countIn = CountIn(
            clicks: 0, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 10_000)

        // Act
        let output = Self.render(renderer, Self.playing(from: 25, after: countIn), blocks: 40)

        // Assert: silent until then, sounding from that frame
        #expect(output[..<10_000].allSatisfy { $0 == 0 })
        #expect(output[10_000] != 0)
    }

    @Test func theSongHoldsAtItsStartThroughTheCountIn() throws {
        // Arrange
        let renderer = try Self.renderer(tone: true)
        let countIn = CountIn(
            clicks: 0, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 20_000)
        let control = Self.playing(from: 22_050, after: countIn)

        // Act: into the count-in, then past it
        _ = Self.render(renderer, control, blocks: 20)
        let counting = renderer.playhead()
        _ = Self.render(renderer, control, blocks: 40)

        // Assert
        #expect(counting.frame == 22_050)
        #expect(counting.rate == 0)
        #expect(renderer.playhead().frame > 22_050)
    }

    @Test func aBlockOfTheCountInSaysWhenTheSongWillBeHeard() throws {
        // Arrange: what places a take recorded from the count-in on
        let renderer = try Self.renderer(tone: true)
        let countIn = CountIn(
            clicks: 0, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 10_000)

        // Act
        _ = Self.render(renderer, Self.playing(from: 22_050, after: countIn), blocks: 1)

        // Assert
        let heard = try #require(renderer.heard)
        #expect(heard.outputFrame == 10_000)
        #expect(heard.source == 22_050)
    }

    @Test func theBlockTheSongStartsInSaysWhereInItTheSongIsHeard() throws {
        // Arrange: the song 488 frames into the second block
        let renderer = try Self.renderer(tone: true)
        let countIn = CountIn(
            clicks: 0, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 1_000)
        let control = Self.playing(from: 22_050, after: countIn)
        _ = Self.render(renderer, control, blocks: 1)

        // Act
        _ = Self.render(renderer, control, blocks: 1)

        // Assert
        let heard = try #require(renderer.heard)
        #expect(heard.outputFrame == 488)
        #expect(heard.source == 22_050)
    }

    /// The beat lights count the count-in as heard: a listener behind
    /// the output, its latency, hears its last beat until the song
    /// reaches them, after the song is put out.
    @Test func itsLastBeatIsHeardUntilTheSongReachesAListenerBehind() throws {
        // Arrange: four clicks 5,000 apart, the song from 20,000, played
        // past it as put out
        let renderer = try Self.renderer(tone: false)
        let countIn = CountIn(
            clicks: 4, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 20_000)
        _ = Self.render(renderer, Self.playing(after: countIn), blocks: 40)

        // Act
        let atTheOutput = renderer.countInBeatHeard()
        let behind = renderer.countInBeatHeard(framesBehind: 1_024)

        // Assert: 1,024 behind 20,480 is 19,456, after the fourth click
        #expect(atTheOutput == nil)
        #expect(behind == 3)
    }

    @Test func theCountInWaitsForPlay() throws {
        // Arrange: asked for while paused
        let renderer = try Self.renderer(tone: false)
        let countIn = CountIn(
            clicks: 2, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 10_000)
        var control = Self.playing(after: countIn)
        control.isPlaying = false
        _ = Self.render(renderer, control, blocks: 10)

        // Act
        control.isPlaying = true
        let output = Self.render(renderer, control, blocks: 30)

        // Assert
        let sounding = [Self.soundStart(accented: true), 5_000 + Self.soundStart(accented: false)]
        #expect(clickStarts(in: output) == sounding)
    }

    @Test func aPauseInTheCountInEndsIt() throws {
        // Arrange: counting in
        let renderer = try Self.renderer(tone: true)
        let countIn = CountIn(
            clicks: 0, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 30_000)
        var control = Self.playing(from: 25, after: countIn)
        _ = Self.render(renderer, control, blocks: 10)
        control.isPlaying = false
        _ = Self.render(renderer, control, blocks: 2)

        // Act
        control.isPlaying = true
        let output = Self.render(renderer, control, blocks: 2)

        // Assert: the song plays at once
        #expect(output[0] != 0)
    }
}

/// Planning a count-in from the song's click: bars of it, ending a click
/// before the first the song plays, starting on a bar's first beat.
struct CountInPlanTests {
    private static let rate = 44_100.0

    /// The song's click on beats every half second from `first` seconds.
    /// The song's click on at its loudest, so a count-in's clicks are too.
    private static let fullClick = SongClickSetting(volume: 1)

    private static func clicks(from first: Double, count: Int = 9) -> [ClickGrid.Click] {
        ClickGrid.asFound.clicks(onBeatsAt: (0..<count).map { first + Double($0) * 0.5 })
    }

    @Test func twoBarsLeadToTheSongsFirstClick() throws {
        // Arrange
        let clicks = Self.clicks(from: 1)

        // Act
        let countIn = try #require(
            CountIn(
                bars: 2, before: clicks, of: ClickBar(beats: 4), from: 0,
                outputFramesPerSecond: Self.rate, loudAs: Self.fullClick))

        // Assert: eight clicks from three seconds before the song, the
        // last half a second before its first click at 1 s
        #expect(
            countIn
                == CountIn(
                    clicks: 8, firstClick: 0, spacing: 22_050, beatsPerBar: 4,
                    songStarts: 132_300))
    }

    /// The person turned the song's click down, then off: a run's
    /// count-in is as quiet as they left it.
    @Test func aCountInIsAsLoudAsThePersonSetTheClickOnOrOff() throws {
        // Arrange
        var click = SongClickSetting(volume: 0.3)
        click.turnOff()

        // Act
        let countIn = try #require(
            CountIn(
                bars: 2, before: Self.clicks(from: 1), of: ClickBar(beats: 4), from: 0,
                outputFramesPerSecond: Self.rate, loudAs: click))

        // Assert
        #expect(countIn.volume == 0.3)
    }

    @Test func aPickupIsCountedAsPartOfTheLastBar() throws {
        // Arrange: the song's bars begin on its second click
        let clicks = Self.clicks(from: 1)

        // Act
        let countIn = try #require(
            CountIn(
                bars: 2, before: clicks, of: ClickBar(beats: 4, accentOffset: 1), from: 0,
                outputFramesPerSecond: Self.rate, loudAs: Self.fullClick))

        // Assert: seven clicks, the song's first click the eighth
        #expect(
            countIn
                == CountIn(
                    clicks: 7, firstClick: 0, spacing: 22_050, beatsPerBar: 4,
                    songStarts: 110_250))
    }

    @Test func aLongIntroPlaysUnderTheCountIn() throws {
        // Arrange: the first click ten seconds in
        let clicks = Self.clicks(from: 10)

        // Act
        let countIn = try #require(
            CountIn(
                bars: 2, before: clicks, of: ClickBar(beats: 4), from: 0,
                outputFramesPerSecond: Self.rate, loudAs: SongClickSetting()))

        // Assert: the song starts at once, the clicks from 6 s
        #expect(countIn.songStarts == 0)
        #expect(countIn.firstClick == 264_600)
    }

    @Test func atHalfSpeedItTakesTwiceAsLong() throws {
        // Arrange
        let clicks = Self.clicks(from: 1)

        // Act
        let countIn = try #require(
            CountIn(
                bars: 2, before: clicks, of: ClickBar(beats: 4), from: 0,
                outputFramesPerSecond: 2 * Self.rate, loudAs: SongClickSetting()))

        // Assert
        #expect(countIn.spacing == 44_100)
        #expect(countIn.songStarts == 264_600)
    }

    @Test func fromMidSongItLeadsToTheNextClick() throws {
        // Arrange: from 2.25 s, the next click at 2.5 s is a bar's last
        let clicks = Self.clicks(from: 1)

        // Act
        let countIn = try #require(
            CountIn(
                bars: 2, before: clicks, of: ClickBar(beats: 4), from: 2.25,
                outputFramesPerSecond: Self.rate, loudAs: SongClickSetting()))

        // Assert: seven clicks from 1 s before the song's 0, so 3.25 s
        // before 2.25 s
        #expect(countIn.clicks == 7)
        #expect(countIn.songStarts == 143_325)
        #expect(countIn.firstClick == 0)
    }

    /// Counted in to 2.25 s: its last click is on the song's beat at 2 s,
    /// where a take is kept from, so a strum or a lead-in note played on
    /// that beat is the part's, at any speed.
    @Test(arguments: [1.0, 0.5])
    func itsLastClickIsOnTheSongsBeatBeforeWhereTheSongComesIn(speed: Double) throws {
        // Arrange
        let countIn = try #require(
            CountIn(
                bars: 2, before: Self.clicks(from: 1), of: ClickBar(beats: 4), from: 2.25,
                outputFramesPerSecond: Self.rate / speed, loudAs: SongClickSetting()))

        // Act
        let lastClick = countIn.songFrame(ofLastClickCountingInTo: 99_225, atSpeed: speed)

        // Assert
        #expect(lastClick == 88_200)
    }

    /// From a beat, its last click is the beat before.
    @Test func fromABeatItsLastClickIsTheBeatBefore() throws {
        // Arrange
        let countIn = try #require(
            CountIn(
                bars: 2, before: Self.clicks(from: 1), of: ClickBar(beats: 4), from: 2.5,
                outputFramesPerSecond: Self.rate, loudAs: SongClickSetting()))

        // Act
        let lastClick = countIn.songFrame(ofLastClickCountingInTo: 110_250, atSpeed: 1)

        // Assert
        #expect(lastClick == 88_200)
    }

    @Test func aCountInWithNoClicksKeepsFromWhereTheSongComesIn() {
        // Arrange: a count-in only holding the song
        let countIn = CountIn(
            clicks: 0, firstClick: 0, spacing: 1, beatsPerBar: 1, songStarts: 10_000)

        // Act
        let lastClick = countIn.songFrame(ofLastClickCountingInTo: 99_225, atSpeed: 1)

        // Assert
        #expect(lastClick == 99_225)
    }

    @Test(arguments: [0, 1])
    func noCountInWithoutTwoClicksToTimeIt(clickCount: Int) {
        // Arrange
        let clicks = Self.clicks(from: 1, count: clickCount)

        // Act
        let countIn = CountIn(
            bars: 2, before: clicks, of: ClickBar(beats: 4), from: 0,
            outputFramesPerSecond: Self.rate, loudAs: SongClickSetting())

        // Assert
        #expect(countIn == nil)
    }
}
