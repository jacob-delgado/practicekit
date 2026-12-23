import AVFAudio
import AudioEngine
import Testing

/// The looper in the rig, driven through its own render and capture
/// blocks with the host times a device would give them: at 1,000 frames a
/// second and 120 BPM a bar is 2,000 frames, and each block 500 frames,
/// half a second.
@MainActor
struct RigLooperTests {
    private static let rate = 1_000.0
    private static let block = 500

    private static func looper() -> RigLooper {
        let looper = RigLooper(sampleRate: rate)
        looper.control.bpm = 120
        looper.control.bars = 1
        looper.control.backingVolume = 0
        return looper
    }

    /// The host time `seconds` into the test.
    private static func host(_ seconds: Double) -> UInt64 {
        AVAudioTime.hostTime(forSeconds: 1_000 + seconds)
    }

    /// Guitar whose every sample says when it was played: clock frame /
    /// 10,000.
    private static func guitar(from frame: Int) -> [Float] {
        (frame..<frame + block).map { Float($0) / 10_000 }
    }

    /// One block's time: the input's block, then the engine's render of
    /// it, both at `seconds`.
    @discardableResult
    private static func play(
        _ looper: RigLooper, _ samples: [Float], at seconds: Double
    ) -> [Float] {
        looper.receiveOffline(samples, atHostTime: host(seconds))
        return looper.renderOffline(frames: block, atHostTime: host(seconds))
    }

    @Test func anOverdubAfterTheRigStartsAgainLandsWhereItWasPlayed() {
        // Arrange: a one-bar loop of silence recorded from the clock's
        // start, then input the stopping engine never read
        let looper = Self.looper()
        looper.control.record += 1
        for index in 0..<6 {
            Self.play(looper, [Float](repeating: 0, count: Self.block), at: Double(index) / 2)
        }
        looper.receiveOffline(
            [Float](repeating: -1, count: Self.block), atHostTime: Self.host(3))
        looper.rigStopped()

        // Act: the amp back on ten seconds later, its clock on from frame
        // 3,000, an overdub asked for on the loop's next start (4,000),
        // and four bars played
        looper.restartCapture()
        var heard: [Float] = []
        for index in 0..<10 {
            if index == 1 { looper.control.record += 1 }
            let frame = 3_000 + index * Self.block
            heard += Self.play(looper, Self.guitar(from: frame), at: 13 + Double(index) / 2)
        }

        // Assert: two layers, the overdub heard from 6,000 as it was played
        // from 4,000, sample for sample, none of the unread input in it
        let loopAgain = heard[3_000...]
        #expect(looper.layerCount == 2)
        #expect(loopAgain.count == 2_000)
        #expect(loopAgain.first == Float(4_000) / 10_000)
        #expect(loopAgain.last == Float(5_999) / 10_000)
        #expect(!loopAgain.contains(-1))
    }
}
