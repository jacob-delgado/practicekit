import AVFAudio
import AudioEngine
import PracticeVocabulary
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

    @Test func theRigStartingAgainPlaysTheLoopFromItsTopAndPlacesAnOverdub() {
        // Arrange: a one-bar loop of silence recorded from the clock's
        // start and played on to the middle of its second pass (3,000),
        // then input the stopping engine never read
        let looper = Self.looper()
        looper.control.record += 1
        for index in 0..<6 {
            Self.play(looper, [Float](repeating: 0, count: Self.block), at: Double(index) / 2)
        }
        looper.receiveOffline(
            [Float](repeating: -1, count: Self.block), atHostTime: Self.host(3))
        looper.rigStopped()

        // Act: the amp back on ten seconds later, its clock on from the
        // loop's top, an overdub asked for on the loop's next start
        // (2,000), and three bars played
        looper.restartCapture()
        var heard: [Float] = []
        for index in 0..<12 {
            if index == 1 { looper.control.record += 1 }
            let frame = index * Self.block
            heard += Self.play(looper, Self.guitar(from: frame), at: 13 + Double(index) / 2)
        }

        // Assert: two layers, the overdub heard from 4,000 as it was played
        // from 2,000, sample for sample, none of the unread input in it
        #expect(looper.layerCount == 2)
        #expect(heard[4_000..<6_000].elementsEqual((2_000..<4_000).map { Float($0) / 10_000 }))
        #expect(!heard.contains(-1))
    }

    @Test func anOverdubIsPlacedBackByTheLatency() {
        // Arrange: guitar reaching the looper 100 frames after it was
        // played along with what was heard, and a one-bar loop of silence
        // recorded from the clock's start
        let looper = Self.looper()
        looper.latencyFrames = 100
        looper.control.record += 1
        let silence = [Float](repeating: 0, count: Self.block)
        var heard: [Float] = []
        for index in 0..<5 {
            heard += Self.play(looper, silence, at: Double(index) / 2)
        }

        // Act: an overdub asked at 2,500, from the next loop start
        // (4,000), the guitar played from 3,000 on
        looper.control.record += 1
        for index in 5..<16 {
            let frame = index * Self.block
            let samples = index < 6 ? silence : Self.guitar(from: frame - 100)
            heard += Self.play(looper, samples, at: Double(index) / 2)
        }

        // Assert: the overdub heard as the loop comes round (6,000 on)
        // holds what was played from 4,000, sample for sample
        #expect(looper.layerCount == 2)
        #expect(heard[6_000..<8_000].elementsEqual((4_000..<6_000).map { Float($0) / 10_000 }))
    }

    @Test func stopLooperKeepsAnOverdubBeingRecorded() {
        // Arrange: a one-bar loop of silence, and an overdub recording
        // from the loop's top (2,000) for half a bar
        let looper = Self.looper()
        looper.control.record += 1
        for index in 0..<4 {
            Self.play(looper, [Float](repeating: 0, count: Self.block), at: Double(index) / 2)
        }
        looper.control.record += 1
        for index in 4..<6 {
            Self.play(looper, Self.guitar(from: index * Self.block), at: Double(index) / 2)
        }

        // Act: Stop Looper as it records, then Start Looper
        looper.takenOut()
        looper.restartCapture()
        Self.play(looper, [Float](repeating: 0, count: Self.block), at: 13)

        // Assert: the overdub kept as played
        #expect(looper.layerCount == 2)
        #expect(looper.phase == .looping)
    }

    /// The looper's two captures of the guitar: as it comes in, or after
    /// the rig, as the person chose (``RigPlayer/attach(_:wet:)``).
    enum Capture: CaseIterable {
        case asItComesIn, afterTheRig

        /// Hands `looper` an interface's `inputs`, the guitar heard on
        /// input `channel`, at host time `hostTime`.
        @MainActor
        func hand(
            _ inputs: [[Float]], to looper: RigLooper, heardOn channel: InputChannel,
            atHostTime hostTime: UInt64
        ) {
            switch self {
            case .asItComesIn: looper.receiveOffline(inputs, heardOn: channel, atHostTime: hostTime)
            case .afterTheRig: looper.tapOffline(inputs, heardOn: channel, atHostTime: hostTime)
            }
        }
    }

    @Test(arguments: Capture.allCases)
    func anOverdubRecordsTheInputSettingsChose(capture: Capture) {
        // Arrange: a two-input interface, the guitar in input 2, Settings
        // choosing it; a one-bar loop of silence recorded from the clock's
        // start
        let looper = Self.looper()
        let silence = [Float](repeating: 0, count: Self.block)
        looper.control.record += 1
        var heard: [Float] = []
        for index in 0..<5 {
            heard += Self.play(looper, silence, at: Double(index) / 2)
        }

        // Act: an overdub asked at 2,500, from the next loop start
        // (4,000), the guitar played in input 2 from there on, input 1
        // silent
        looper.control.record += 1
        for index in 5..<16 {
            let seconds = Double(index) / 2
            let inputs = [silence, Self.guitar(from: index * Self.block)]
            capture.hand(
                inputs, to: looper, heardOn: .single(1), atHostTime: Self.host(seconds))
            heard += looper.renderOffline(frames: Self.block, atHostTime: Self.host(seconds))
        }

        // Assert: the overdub heard as the loop comes round (6,000 on)
        // holds input 2's guitar from 4,000, sample for sample
        #expect(looper.layerCount == 2)
        #expect(heard[6_000..<8_000].elementsEqual((4_000..<6_000).map { Float($0) / 10_000 }))
    }

    @Test(arguments: Capture.allCases)
    func anOverdubRecordsAStereoPairFoldedToOne(capture: Capture) {
        // Arrange: a stereo pedal in inputs 1 and 2, Settings choosing
        // the pair; a one-bar loop of silence recorded from the clock's
        // start
        let looper = Self.looper()
        let silence = [Float](repeating: 0, count: Self.block)
        looper.control.record += 1
        var heard: [Float] = []
        for index in 0..<5 {
            heard += Self.play(looper, silence, at: Double(index) / 2)
        }

        // Act: an overdub from the next loop start (4,000), the pedal's
        // left side playing the guitar from there on, its right silent
        looper.control.record += 1
        for index in 5..<16 {
            let seconds = Double(index) / 2
            let inputs = [Self.guitar(from: index * Self.block), silence]
            capture.hand(inputs, to: looper, heardOn: .stereoPair, atHostTime: Self.host(seconds))
            heard += looper.renderOffline(frames: Self.block, atHostTime: Self.host(seconds))
        }

        // Assert: the overdub holds the two sides' average, half the
        // guitar, sample for sample
        #expect(looper.layerCount == 2)
        #expect(
            heard[6_000..<8_000].elementsEqual((4_000..<6_000).map { Float($0) / 10_000 / 2 }))
    }
}
