import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

struct TakePlaybackTests {
    private static let rate = 44_100.0
    private static let block = 512

    /// A renderer over `seconds` of silent stems.
    private static func renderer(seconds: Double) throws -> PracticeRenderer {
        let silence = [Float](repeating: 0, count: Int(seconds * rate))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        return try PracticeRenderer(stems: stems)
    }

    /// The left channel over `blocks` blocks under `control`.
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

    private static func control(
        speed: Double = 1, click: Float = 0, transpose: Semitones = Semitones(0)
    ) -> PlaybackControl {
        var control = PlaybackControl()
        control.isPlaying = true
        control.speed = speed
        control.clickVolume = click
        control.transpose = transpose
        return control
    }

    /// A take of `count` distinct samples (0.001, 0.002, …), recorded at
    /// `speed` and `pitch` from source frame `start`.
    private static func take(
        start: Int, count: Int, speed: Double = 1, pitch: PlayedPitch = .asRecorded
    ) -> Take {
        Take(
            samples: (1...count).map { Float($0) / 1_000 }, sourceStart: start, speed: speed,
            pitch: pitch)
    }

    @Test func aTakeStartsOnTheSameFrameAsTheClickOnItsBeat() throws {
        // Arrange: a beat and a take both at source frame 22,050
        let clicked = try Self.renderer(seconds: 2)
        clicked.use(BeatList(frames: [22_050]))
        let taken = try Self.renderer(seconds: 2)
        taken.use(TakeList([Self.take(start: 22_050, count: 500)]))

        // Act
        let click = Self.render(clicked, Self.control(click: 1), blocks: 100)
        let take = Self.render(taken, Self.control(), blocks: 100)

        // Assert: the same output frame, to the sample
        let clickStart = click.firstIndex { $0 != 0 }
        let takeStart = take.firstIndex { $0 != 0 }
        #expect(clickStart != nil)
        #expect(takeStart == clickStart)
    }

    @Test func deletingTheTakePlayingStopsItWithoutACrash() throws {
        // Arrange: the second of two takes is playing
        let renderer = try Self.renderer(seconds: 4)
        let early = Self.take(start: 100, count: 200)
        let playing = Self.take(start: 1_000, count: 40_000)
        renderer.use(TakeList([early, playing]))
        let before = Self.render(renderer, Self.control(), blocks: 40)

        // Act: it's deleted, leaving a list with one take
        renderer.use(TakeList([early]))
        let after = Self.render(renderer, Self.control(), blocks: 40)

        // Assert: it was heard, and then nothing (the early take is long done)
        #expect(before.contains { $0 != 0 })
        #expect(after.allSatisfy { $0 == 0 })
    }

    @Test func aTakeStillAheadPlaysFromTheNewList() throws {
        // Arrange: a take further on, after another is deleted mid-play
        let renderer = try Self.renderer(seconds: 4)
        let deleted = Self.take(start: 1_000, count: 40_000)
        let ahead = Self.take(start: 20_000, count: 500)
        renderer.use(TakeList([deleted, ahead]))
        let before = Self.render(renderer, Self.control(), blocks: 20)
        #expect(before.contains { $0 != 0 })

        // Act
        renderer.use(TakeList([ahead]))
        let output = Self.render(renderer, Self.control(), blocks: 100)

        // Assert: the take ahead plays in full, once
        #expect(output.filter { $0 != 0 }.count == 500)
    }

    @Test func aTakePlaysEverySampleInOrderOnce() throws {
        // Arrange
        let renderer = try Self.renderer(seconds: 2)
        renderer.use(TakeList([Self.take(start: 1_000, count: 3_000)]))

        // Act
        let output = Self.render(renderer, Self.control(), blocks: 100)

        // Assert: 0.001 to 3.000, contiguous across blocks, then silence
        let start = try #require(output.firstIndex { $0 != 0 })
        #expect(Array(output[start..<start + 3_000]) == (1...3_000).map { Float($0) / 1_000 })
        #expect(output[(start + 3_000)...].allSatisfy { $0 == 0 })
    }

    @Test func aTakeRecordedAtHalfSpeedPlaysAtHalfSpeed() throws {
        // Arrange
        let renderer = try Self.renderer(seconds: 2)
        renderer.use(TakeList([Self.take(start: 2_000, count: 2_000, speed: 0.5)]))

        // Act
        let output = Self.render(renderer, Self.control(speed: 0.5), blocks: 100)

        // Assert: every sample, in order
        let start = try #require(output.firstIndex { $0 != 0 })
        #expect(Array(output[start..<start + 2_000]) == (1...2_000).map { Float($0) / 1_000 })
    }

    @Test func aTakeIsSilentAtAnotherSpeed() throws {
        // Arrange: recorded at 75%, played at 100%
        let renderer = try Self.renderer(seconds: 2)
        renderer.use(TakeList([Self.take(start: 1_000, count: 2_000, speed: 0.75)]))

        // Act
        let output = Self.render(renderer, Self.control(), blocks: 100)

        // Assert
        #expect(output.allSatisfy { $0 == 0 })
    }

    /// The song's pitch now, against a take's recorded at Key +2, 17
    /// cents toward the tuner: in another Key, 5 cents apart (past what
    /// a tuner calls in tune), the correction off, or the Key moved back
    /// by it.
    private static let otherPitches = [
        Semitones(0), Semitones(2), Semitones(2.17 - 0.05), Semitones(0.17),
    ]

    @Test(arguments: otherPitches)
    func aTakeIsSilentAtAnotherPitch(now: Semitones) throws {
        // Arrange
        let renderer = try Self.renderer(seconds: 2)
        let pitch = PlayedPitch(keyShift: .up(2), tuningCorrectionSemitones: 0.17)
        renderer.use(TakeList([Self.take(start: 1_000, count: 2_000, pitch: pitch)]))

        // Act
        let output = Self.render(renderer, Self.control(transpose: now), blocks: 100)

        // Assert
        #expect(output.allSatisfy { $0 == 0 })
    }

    @Test func aTakePlaysAtThePitchItWasRecordedAt() throws {
        // Arrange: recorded at Key +2, 17 cents toward the tuner
        let renderer = try Self.renderer(seconds: 2)
        let pitch = PlayedPitch(keyShift: .up(2), tuningCorrectionSemitones: 0.17)
        renderer.use(TakeList([Self.take(start: 1_000, count: 2_000, pitch: pitch)]))

        // Act
        let output = Self.render(
            renderer, Self.control(transpose: Semitones(pitch.semitones)), blocks: 100)

        // Assert
        #expect(output.contains { $0 != 0 })
    }

    @Test func aTakePlaysWithinWhatATunerCallsInTuneOfItsPitch() throws {
        // Arrange: recorded at Key +2, 17 cents toward the tuner; the song
        // measured again a cent apart, as Import Again of another copy
        // of the same recording may measure it
        let renderer = try Self.renderer(seconds: 2)
        let pitch = PlayedPitch(keyShift: .up(2), tuningCorrectionSemitones: 0.17)
        renderer.use(TakeList([Self.take(start: 1_000, count: 2_000, pitch: pitch)]))

        // Act
        let output = Self.render(
            renderer, Self.control(transpose: Semitones(pitch.semitones + 0.01)), blocks: 100)

        // Assert
        #expect(output.contains { $0 != 0 })
    }

    @Test func aKeyChangedWhileATakePlaysSilencesIt() throws {
        // Arrange: a take from the start, recorded as the song is
        let renderer = try Self.renderer(seconds: 2)
        renderer.use(TakeList([Self.take(start: 0, count: 40_000)]))
        _ = Self.render(renderer, Self.control(), blocks: 10)

        // Act: Key up 1
        let output = Self.render(renderer, Self.control(transpose: Semitones(1)), blocks: 30)

        // Assert: silent once the change lands, a stretcher's delay on
        #expect(output.suffix(5_000).allSatisfy { $0 == 0 })
    }

    @Test func joiningPartWayThroughATakePicksUpWhereTheSongIs() throws {
        // Arrange: a take from frame 0; play from frame 10,000
        let renderer = try Self.renderer(seconds: 2)
        renderer.use(TakeList([Self.take(start: 0, count: 40_000)]))
        var control = Self.control()
        control.seek = SeekRequest(frame: 10_000, generation: 1)

        // Act
        let output = Self.render(renderer, control, blocks: 20)

        // Assert: past the fade-in, the take's sample for the song frame
        // heard, starting from its 10,001st
        let faded = Int(PracticeRenderer.fadeSeconds * Self.rate)
        #expect(abs(output[faded] - Float(10_001 + faded) / 1_000) < 0.0005)
    }
}
