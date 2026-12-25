import AVFAudio
import AudioEngine
import Foundation
import Testing

/// The take's receiver, handed a block on a thread of its own, as the
/// input hands it over: it records what it's handed. Its isolation is
/// SwiftLint's to hold (AudioEngine/CLAUDE.md, *Which code runs where*),
/// not this test's, which would pass on the main actor too.
@MainActor
struct TakeInputThreadTests {
    @Test func aBlockTheInputThreadHandsOverIsRecorded() async throws {
        // Arrange: a take begun with no input, and what its sink is given
        let recorder = TakeRecorder(engine: AVAudioEngine())
        recorder.startOffline(sampleRate: 48_000)
        nonisolated(unsafe) let receive = recorder.inputReceiver()
        let played = [Float](repeating: 0.5, count: 4_800)

        // Act: a tenth of a second heard at host second 100, on a thread
        // of its own, as the input hands it over
        await withCheckedContinuation { (handed: CheckedContinuation<Void, Never>) in
            Thread {
                var time = AudioTimeStamp()
                time.mHostTime = AVAudioTime.hostTime(forSeconds: 100)
                time.mFlags = .hostTimeValid
                var samples = played
                samples.withUnsafeMutableBufferPointer { buffer in
                    var list = AudioBufferList(
                        mNumberBuffers: 1,
                        mBuffers: AudioBuffer(
                            mNumberChannels: 1, mDataByteSize: UInt32(buffer.count * 4),
                            mData: buffer.baseAddress))
                    _ = receive(&time, AVAudioFrameCount(buffer.count), &list)
                }
                handed.resume()
            }.start()
        }

        // Assert: recorded, from the song's first frame heard then
        let heardThen = TakeAnchor(hostSeconds: 100, source: 0, speed: 1, sampleRate: 48_000)
        let recording = recorder.stop(
            anchor: heardThen, inputLatency: 0, outputLatency: 0, songRate: 48_000)
        let take = try #require(recording).take()
        #expect(take.samples.count == played.count)
        #expect(take.samples[played.count / 2] == 0.5)
    }
}
