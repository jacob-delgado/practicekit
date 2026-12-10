import Audio
import AudioEngine
import Foundation
import Library
import Metronome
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

    /// The output frames where a click starts out of silence.
    private static func onsets(in output: [Float]) -> [Int] {
        output.indices.filter { output[$0] != 0 && ($0 == 0 || output[$0 - 1] == 0) }
            .reduce(into: [Int]()) { found, frame in
                if let last = found.last, frame - last < 2_000 { return }
                found.append(frame)
            }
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
        #expect(Self.onsets(in: output) == sounding)
    }

    @Test func eachBarsFirstClickIsAccented() throws {
        // Arrange
        let renderer = try Self.renderer(tone: false)
        let countIn = CountIn(
            clicks: 8, firstClick: 0, spacing: 5_000, beatsPerBar: 4, songStarts: 45_000)

        // Act
        let output = Self.render(renderer, Self.playing(after: countIn), blocks: 90)

        // Assert
        let peaks = Self.onsets(in: output).map { start in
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
        #expect(Self.onsets(in: output) == sounding)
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
