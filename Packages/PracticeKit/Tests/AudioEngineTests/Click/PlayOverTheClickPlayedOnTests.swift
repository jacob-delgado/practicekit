import Audio
import AudioEngine
import Foundation
import Library
import Testing

/// Play over the click played on: the song waits for its own click's
/// first to land on the next in the same place in a bar, and the click
/// played on hands over to it.
struct PlayOverTheClickPlayedOnTests {
    @Test func playLandsTheSongsOwnClickWithNoGapAndNoDouble() throws {
        // Arrange: clicking while paused for 60 blocks, mid-beat
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.isClickPlayedOn = true
        let before = ClickPlayedOnFixture.render(renderer, control, blocks: 60)

        // Act: Play, the song's click on, past the click it hands over on
        control.isPlaying = true
        control.isClickPlayedOn = false
        let after = ClickPlayedOnFixture.render(renderer, control, blocks: 170)

        // Assert: one click every half second throughout, give or take
        // a frame or two, each a click alone
        let output = before + after
        let onsets = clickStarts(in: output)
        let gaps = zip(onsets.dropFirst(), onsets).map { $0 - $1 }
        #expect(onsets.count == 6)
        #expect(onsets.first == 3_075)
        #expect(gaps.allSatisfy { abs($0 - 22_050) <= 2 })
        #expect(startsNotOneClick(in: output, sampleRate: ClickPlayedOnFixture.rate).isEmpty)
    }

    /// Once the song's own click takes over, the click played on stays
    /// heard by a listener behind the output, its latency, until its last
    /// click reaches them: the beat lights count it until then.
    @Test func handedOverItIsHeardUntilAListenerBehindReachesItsLastClick() throws {
        // Arrange: clicking while paused, then Play, block by block until
        // the song's own click takes over as put out
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.isClickPlayedOn = true
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 60)
        control.isPlaying = true
        control.isClickPlayedOn = false
        var blocks = 0
        while renderer.isClickPlayedOnHeard(), blocks < 1_000 {
            _ = ClickPlayedOnFixture.render(renderer, control, blocks: 1)
            blocks += 1
        }

        // Act: a listener 4,096 frames behind, then 4,096 frames on
        let behindHears = renderer.isClickPlayedOnHeard(framesBehind: 4_096)
        _ = ClickPlayedOnFixture.render(
            renderer, control, blocks: 4_096 / ClickPlayedOnFixture.block)

        // Assert
        #expect(blocks < 1_000)
        #expect(behindHears)
        #expect(!renderer.isClickPlayedOnHeard(framesBehind: 4_096))
    }

    /// Whether each click in `output` is accented: louder than the rest.
    private static func accents(in output: [Float]) -> [Bool] {
        let peaks = clickStarts(in: output).map { start in
            output[start..<min(start + 1_000, output.count)].map(abs).max() ?? 0
        }
        let loudest = peaks.max() ?? 0
        return peaks.map { $0 > loudest * 0.85 }
    }

    @Test func playComesInOnTheBarPlayedOnSoTheBarAcrossItIsWhole() throws {
        // Arrange: paused just before a bar's first click, four to a bar,
        // the click played on clicking that one and the next: two of the
        // bar
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 90_000)
        control.isClickPlayedOn = true
        let before = ClickPlayedOnFixture.render(renderer, control, blocks: 100)

        // Act: Play
        control.isPlaying = true
        control.isClickPlayedOn = false
        let after = ClickPlayedOnFixture.render(renderer, control, blocks: 300)

        // Assert: the song's first click, a bar's first, comes in on the
        // next bar line played on, so an accent every fourth click
        // throughout
        let heard = Self.accents(in: before + after)
        #expect(heard.indices.filter { heard[$0] } == [0, 4, 8])
    }

    /// Play into a loop a bar early, or at the loop's start after its
    /// passes: the jump and Play in one change of the controls.
    @Test func playWithAJumpHandsOverFromTheClickPlayedOn() throws {
        // Arrange: clicking while paused for 60 blocks, mid-beat
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.isClickPlayedOn = true
        let before = ClickPlayedOnFixture.render(renderer, control, blocks: 60)

        // Act: Play from 70,000
        control.seek = SeekRequest(frame: 70_000, generation: 2)
        control.isPlaying = true
        control.isClickPlayedOn = false
        let after = ClickPlayedOnFixture.render(renderer, control, blocks: 120)

        // Assert: one click every half second throughout; the song held
        // until 40,000 output frames in, its first click 7,175 frames on
        // landing on the click played on, then played from 70,000
        let onsets = clickStarts(in: before + after)
        #expect(onsets.count == 5)
        #expect(onsets.adjacentGaps.allSatisfy { abs($0 - 22_050) <= 2 })
        let played = 180 * ClickPlayedOnFixture.block - 40_000
        #expect(abs(renderer.playhead().frame - Double(70_000 + played)) <= 2)
    }

    @Test func playStartsTheSongWhereItWasPausedWaitingForTheClick() throws {
        // Arrange
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.isClickPlayedOn = true
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 60)

        // Act: Play, then two seconds more
        control.isPlaying = true
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 120)

        // Assert: held until 88,200 output frames in, the song 3,075 frames
        // before its next click, the second of a bar, which comes in on the
        // next second of a bar played on, then played from where it paused
        let played = 180 * ClickPlayedOnFixture.block - 88_200
        #expect(abs(renderer.playhead().frame - Double(30_000 + played)) <= 2)
    }

    /// The click silenced while the song waits for it, turned off or held
    /// for the metronome, leaves nothing to wait for: the song comes in
    /// at once rather than sitting silent for the rest of the bar.
    @Test func silencedWhileTheSongWaitsTheSongComesInAtOnce() throws {
        // Arrange: clicking while paused, then Play, the song waiting
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.isClickPlayedOn = true
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 60)
        control.isPlaying = true
        control.isClickPlayedOn = false
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 10)

        // Act: silenced in the wait, then 20 blocks
        control.clickVolume = 0
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 20)

        // Assert: played from where it waited for all 20
        #expect(
            abs(renderer.playhead().frame - Double(30_000 + 20 * ClickPlayedOnFixture.block)) <= 2)
    }

    /// Waiting for the bar's place would wait up to a long bar: past
    /// about 4 seconds, the next beat is soon enough.
    @Test func aBarLongerThanFourSecondsComesInOnTheNextBeat() throws {
        // Arrange: 6 a bar at half speed, a bar 6 seconds long
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000, speed: 0.5)
        control.beatsPerBar = 6
        control.isClickPlayedOn = true
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 60)

        // Act: Play
        control.isPlaying = true
        control.isClickPlayedOn = false
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 200)

        // Assert: held until the click played on reaches 55,125, its next
        // beat, 13,380 output frames, the song's first click 3,075 frames
        // in landing there, then played at half speed
        let played = (200 * ClickPlayedOnFixture.block - 13_380) / 2
        #expect(abs(renderer.playhead().frame - Double(30_000 + played)) <= 2)
    }

    @Test func pausedWhileTheSongWaitsNeitherClicksNorPlays() throws {
        // Arrange: clicking while paused, then Play, the song waiting
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.isClickPlayedOn = true
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 60)
        control.isPlaying = true
        control.isClickPlayedOn = false
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 10)

        // Act: paused in the wait
        control.isPlaying = false
        let after = ClickPlayedOnFixture.render(renderer, control, blocks: 200)

        // Assert: silent once the click sounding rings out, and where it was
        #expect(clickStarts(in: after).isEmpty)
        #expect(renderer.playhead().frame == 30_000)
    }

    @Test func aCountInAskedForOverTheClickPlayedOnIsKept() throws {
        // Arrange: clicking while paused, then a run's count-in asked for
        // a block before Play, as two changes of the controls can come
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.isClickPlayedOn = true
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 10)
        control.seek = SeekRequest(
            frame: 50_000, generation: 2,
            countIn: CountIn(
                clicks: 4, firstClick: 0, spacing: 22_050, beatsPerBar: 4, songStarts: 88_200))
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 1)

        // Act: Play
        control.isPlaying = true
        control.isClickPlayedOn = false
        let onsets = clickStarts(in: ClickPlayedOnFixture.render(renderer, control, blocks: 160))

        // Assert: the count-in's clicks, the song waiting for its end
        #expect(onsets == [0, 22_050, 44_100, 66_150])
        #expect(renderer.playhead().frame == 50_000)
    }

    @Test func aSpeedChangedWhileTheSongWaitsKeepsTheClickSteady() throws {
        // Arrange: clicking while paused, then Play, the song waiting for
        // its click
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.isClickPlayedOn = true
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 60)
        control.isPlaying = true
        control.isClickPlayedOn = false
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 10)

        // Act: half speed while it waits
        control.speed = 0.5
        let onsets = clickStarts(in: ClickPlayedOnFixture.render(renderer, control, blocks: 400))

        // Assert: after the first click at the new speed, one every half
        // second of song, a second at half speed, the song's own too
        let gaps = onsets.adjacentGaps.dropFirst()
        #expect(gaps.count >= 3)
        #expect(gaps.allSatisfy { abs($0 - 44_100) <= 2 })
    }

    @Test func playInTheLoopsRestPlaysTheLoopAgainOnTheClick() throws {
        // Arrange: a loop over two beats with a beat's rest after each
        // pass, paused in the rest, and the click played on, a click to a
        // bar
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.beatsPerBar = 1
        control.loop = 30_000..<70_000
        control.loopRest = 22_050
        control.isPlaying = true
        while renderer.playhead().frame < 70_000 {
            _ = ClickPlayedOnFixture.render(renderer, control, blocks: 1)
        }
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 4)
        control.isPlaying = false
        control.isClickPlayedOn = true
        let before = ClickPlayedOnFixture.render(renderer, control, blocks: 20)

        // Act: Play, following where the song is heard
        control.isPlaying = true
        control.isClickPlayedOn = false
        var after: [Float] = []
        var heard: [Double] = []
        for _ in 0..<300 {
            after += ClickPlayedOnFixture.render(renderer, control, blocks: 1)
            heard.append(renderer.playhead().frame)
        }

        // Assert: the rest's end, about 39 blocks on; then the loop again,
        // never past its end, its clicks on the played-on ones' beat: a
        // beat apart, or a pass's end and rest
        let gaps = clickStarts(in: before + after).adjacentGaps
        #expect(heard.prefix(38).allSatisfy { $0 == 30_000 })
        #expect(heard.allSatisfy { $0 <= 70_000 })
        #expect(heard.contains { (30_000..<70_000).contains($0) })
        #expect(gaps.allSatisfy { abs($0 - 22_050) <= 2 || abs($0 - 40_000) <= 2 })
    }
}

extension [Int] {
    /// How far each element is from the one before.
    fileprivate var adjacentGaps: [Int] { zip(dropFirst(), self).map { $0 - $1 } }
}
