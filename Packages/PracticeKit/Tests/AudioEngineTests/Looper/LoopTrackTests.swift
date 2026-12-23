import AudioEngine
import Testing

/// The looper at 1,000 frames a second and 120 BPM: a bar is 2,000 frames.
struct LoopTrackTests {
    private static let rate = 1_000.0

    private static func control(bars: Int = 1) -> LooperControl {
        var control = LooperControl()
        control.bpm = 120
        control.bars = bars
        control.backingVolume = 0
        return control
    }

    /// Renders `frames` and returns them.
    @discardableResult
    private static func render(_ track: LoopTrack, _ control: LooperControl, frames: Int) -> [Float]
    {
        var out = [Float](repeating: 0, count: frames)
        out.withUnsafeMutableBufferPointer { track.render(control, into: $0) }
        return out
    }

    /// Guitar whose every sample says when it was played: frame / 10,000.
    private static func play(_ track: LoopTrack, from start: Int, frames: Int) {
        let samples = (start..<start + frames).map { Float($0) / 10_000 }
        samples.withUnsafeBufferPointer { track.capture($0, at: start) }
    }

    @Test func aRecordingStartsOnTheNextBarAndLoopsExactly() {
        // Arrange: asked half-way through the first bar
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 500)
        control.record += 1

        // Act: play through two bars, then listen to the next
        for start in stride(from: 500, to: 4_000, by: 500) {
            Self.render(track, control, frames: 500)
            Self.play(track, from: start, frames: 500)
        }
        let heard = Self.render(track, control, frames: 2_000)

        // Assert: bar two (frames 2,000 to 3,999) comes back, sample for sample
        #expect(track.phase == .looping)
        #expect(track.loopFrames == 2_000)
        #expect(heard[0] == 0.2)
        #expect(heard[1_999] == 0.3999)
    }

    @Test func guitarArrivingLateStillLandsInItsLoop() {
        // Arrange: recording bar two
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 4_100)

        // Act: the bar's last 100 frames arrive after its loop began
        Self.play(track, from: 3_900, frames: 100)
        Self.render(track, control, frames: 1_799)
        let heard = Self.render(track, control, frames: 100)

        // Assert: the loop's frame 1,900 (played at 3,900) at 5,900
        #expect(heard[0] == 0.39)
    }

    @Test func anOverdubStartsOnTheLoopAndAddsALayer() {
        // Arrange: a one-bar loop of 0.1s
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 1_999)
        [Float](repeating: 0.1, count: 2_000).withUnsafeBufferPointer {
            track.capture($0, at: 2_000)
        }
        Self.render(track, control, frames: 2_500)

        // Act: overdub 0.2s from the next loop start (frame 6,000)
        control.record += 1
        Self.render(track, control, frames: 1_500)
        [Float](repeating: 0.2, count: 2_000).withUnsafeBufferPointer {
            track.capture($0, at: 6_000)
        }
        Self.render(track, control, frames: 2_000)
        let heard = Self.render(track, control, frames: 10)

        // Assert
        #expect(track.layerCount == 2)
        #expect(abs(heard[0] - 0.3) < 0.000_1)
    }

    @Test func undoTakesOffTheNewestLayerAndClearEmptiesTheLoop() {
        // Arrange: two layers, as above
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 4_500)
        control.record += 1
        Self.render(track, control, frames: 3_500)
        let before = track.layerCount

        // Act
        control.undo += 1
        Self.render(track, control, frames: 10)
        let afterUndo = track.layerCount
        control.clear += 1
        Self.render(track, control, frames: 10)

        // Assert
        #expect(before == 2)
        #expect(afterUndo == 1)
        #expect(track.layerCount == 0)
        #expect(track.phase == .empty)
    }

    @Test(arguments: [LoopTrack.Phase.armed, .recording])
    func undoDuringAnOverdubCancelsIt(_ phase: LoopTrack.Phase) throws {
        // Arrange: a one-bar loop of 0.1s, then an overdub of 0.2s armed
        // for the next loop start (6,000), or recording from it
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 1_999)
        [Float](repeating: 0.1, count: 2_000).withUnsafeBufferPointer {
            track.capture($0, at: 2_000)
        }
        Self.render(track, control, frames: 2_500)
        control.record += 1
        Self.render(track, control, frames: phase == .armed ? 100 : 2_000)
        [Float](repeating: 0.2, count: 500).withUnsafeBufferPointer {
            track.capture($0, at: 6_000)
        }
        try #require(track.phase == phase)

        // Act
        control.undo += 1
        Self.render(track, control, frames: 4_000)
        let heard = Self.render(track, control, frames: 10)

        // Assert: the overdub gone, the first layer looping alone
        #expect(track.phase == .looping)
        #expect(track.layerCount == 1)
        #expect(abs(heard[0] - 0.1) < 0.000_1)
    }

    @Test func anOverdubCutByAStopLeavesTheLayersLooping() {
        // Arrange: a one-bar loop of 0.1s, and 0.2s being overdubbed on it
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 1_999)
        [Float](repeating: 0.1, count: 2_000).withUnsafeBufferPointer {
            track.capture($0, at: 2_000)
        }
        Self.render(track, control, frames: 2_500)
        control.record += 1
        Self.render(track, control, frames: 2_000)
        [Float](repeating: 0.2, count: 500).withUnsafeBufferPointer {
            track.capture($0, at: 6_000)
        }

        // Act: the amp goes off mid-take; then on, to the loop's start
        track.rigStopped(recordsAsked: control.record)
        Self.render(track, control, frames: 1_500)
        let heard = Self.render(track, control, frames: 10)

        // Assert: the first layer alone, looping on
        #expect(track.phase == .looping)
        #expect(track.layerCount == 1)
        #expect(abs(heard[0] - 0.1) < 0.000_1)
    }

    @Test func theLoopPlaysFromItsTopAfterAStop() {
        // Arrange: a one-bar loop of guitar played from frame 2,000, then
        // played on to its middle
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 1_999)
        Self.play(track, from: 2_000, frames: 2_000)
        Self.render(track, control, frames: 3_000)

        // Act: the amp off, then on
        track.rigStopped(recordsAsked: control.record)
        let heard = Self.render(track, control, frames: 10)

        // Assert: the loop's first ten frames, as played from 2,000
        #expect(heard == (2_000..<2_010).map { Float($0) / 10_000 })
    }

    @Test func aFirstRecordingCutByAStopLeavesTheLooperEmpty() {
        // Arrange: the first loop armed for the next bar
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 10)

        // Act
        track.rigStopped(recordsAsked: control.record)
        Self.render(track, control, frames: 4_000)

        // Assert: nothing recorded, ready to record again
        #expect(track.phase == .empty)
        #expect(track.loopFrames == 0)
        #expect(track.layerCount == 0)
    }

    @Test func aLayerThatWouldFinishInTheStopsTurnIsntKept() throws {
        // Arrange: the first loop, one bar, ten frames from its end
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 3_989)
        try #require(track.phase == .recording)

        // Act: stopped and started again in one turn, before any block
        track.rigStopped(recordsAsked: control.record)
        Self.render(track, control, frames: 512)

        // Assert: cut, so not kept, though its bar ended in the next block
        #expect(track.layerCount == 0)
        #expect(track.loopFrames == 0)
        #expect(track.phase == .empty)
    }

    @Test func aRecordAskedBeforeTheStopNeverArms() {
        // Arrange: Record asked, not yet taken up by a block
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        let before = control
        control.record += 1

        // Act: the stop, then blocks with the control as last read and as now
        track.rigStopped(recordsAsked: control.record)
        Self.render(track, before, frames: 100)
        Self.render(track, control, frames: 4_000)

        // Assert
        #expect(track.phase == .empty)
    }

    @Test func aRecordAskedAfterTheStopArms() {
        // Arrange: a first recording cut by a stop
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 10)
        track.rigStopped(recordsAsked: control.record)

        // Act: Record asked again once the rig plays
        control.record += 1
        Self.render(track, control, frames: 10)

        // Assert: the old take left out, the new one waiting for its bar
        #expect(track.phase == .armed)
    }

    @Test func theGrooveRepeatsOnTheBar() {
        // Arrange: a groove bar with a single hit at its start
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        control.backingVolume = 1
        var bar = [Float](repeating: 0, count: 2_000)
        bar[0] = 1
        track.use(groove: bar)

        // Act
        let heard = Self.render(track, control, frames: 6_000)

        // Assert: the hit on each bar's first frame, nothing between
        #expect([0, 2_000, 4_000].allSatisfy { heard[$0] == 1 })
        #expect(heard.reduce(0, +) == 3)
    }

    @Test func theClickSoundsOnEachBeat() {
        // Arrange
        let track = LoopTrack(sampleRate: 48_000)
        var control = LooperControl()
        control.bpm = 120
        control.backingVolume = 1

        // Act: one bar is 96,000 frames, a beat 24,000
        let heard = Self.render(track, control, frames: 96_000)

        // Assert: sound in the first 30 ms of each beat, silence after
        for beat in 0..<4 {
            let start = beat * 24_000
            #expect(heard[start..<start + 1_440].map(abs).max() ?? 0 > 0.1)
            #expect(heard[start + 2_000..<start + 24_000].allSatisfy { $0 == 0 })
        }
    }
}

/// Stop Looper as it records: an overdub kept as played, anything else
/// left out, as at the rig's own stop.
extension LoopTrackTests {
    @Test func stopLooperKeepsAnOverdubAsPlayedSoFar() throws {
        // Arrange: a one-bar loop of 0.1s, and 0.2s overdubbed on its first
        // 500 frames as it records from 6,000
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: 1_999)
        [Float](repeating: 0.1, count: 2_000).withUnsafeBufferPointer {
            track.capture($0, at: 2_000)
        }
        Self.render(track, control, frames: 2_500)
        control.record += 1
        Self.render(track, control, frames: 2_000)
        [Float](repeating: 0.2, count: 500).withUnsafeBufferPointer {
            track.capture($0, at: 6_000)
        }
        try #require(track.phase == .recording)

        // Act: Stop Looper, then Start Looper, at the loop's top
        track.takenOut(recordsAsked: control.record)
        let heard = Self.render(track, control, frames: 2_000)

        // Assert: the overdub kept as played, silent past where it stopped
        #expect(track.layerCount == 2)
        #expect(track.phase == .looping)
        #expect(abs(heard[0] - 0.3) < 0.000_1)
        #expect(abs(heard[1_000] - 0.1) < 0.000_1)
    }

    @Test(arguments: [LoopTrack.Phase.armed, .recording])
    func stopLooperLeavesOutAnArmedOverdubOrAFirstLoop(_ phase: LoopTrack.Phase) throws {
        // Arrange: an overdub armed on a one-bar loop, or the first loop
        // recording
        let track = LoopTrack(sampleRate: Self.rate)
        var control = Self.control()
        Self.render(track, control, frames: 1)
        control.record += 1
        Self.render(track, control, frames: phase == .armed ? 4_500 : 2_500)
        if phase == .armed { control.record += 1 }
        Self.render(track, control, frames: 10)
        try #require(track.phase == phase)
        let finished = track.layerCount

        // Act
        track.takenOut(recordsAsked: control.record)
        Self.render(track, control, frames: 10)

        // Assert: nothing recorded kept, nothing finished lost
        #expect(track.layerCount == finished)
        #expect(track.phase == (finished > 0 ? .looping : .empty))
    }
}
