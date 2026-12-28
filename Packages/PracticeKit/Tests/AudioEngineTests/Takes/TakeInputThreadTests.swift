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
            anchor: heardThen, inputLatency: 0, outputLatency: 0, songRate: 48_000,
            pitch: .asRecorded)
        let take = try #require(recording).take()
        #expect(take.samples.count == played.count)
        #expect(take.samples[played.count / 2] == 0.5)
    }

    /// How an input block holds two inputs: a buffer each, as the engine
    /// hands them over, or one buffer of both, a frame's two side by side.
    enum Layout: CaseIterable {
        case bufferEach, interleaved
    }

    @Test(arguments: Layout.allCases)
    func aStereoPairIsRecordedFoldedToOne(layout: Layout) async throws {
        // Arrange: a take of a stereo pedal in inputs 1 and 2, Settings
        // choosing the pair, its sides at 0.5 and 0.2
        let recorder = TakeRecorder(engine: AVAudioEngine())
        recorder.startOffline(sampleRate: 48_000, channel: .stereoPair)
        nonisolated(unsafe) let receive = recorder.inputReceiver()
        let frames = 4_800

        // Act: a tenth of a second heard on a thread of its own
        await withCheckedContinuation { (handed: CheckedContinuation<Void, Never>) in
            Thread {
                var time = AudioTimeStamp()
                time.mHostTime = AVAudioTime.hostTime(forSeconds: 100)
                time.mFlags = .hostTimeValid
                Self.hand(frames, of: (0.5, 0.2), laidOut: layout, to: receive, at: &time)
                handed.resume()
            }.start()
        }

        // Assert: the sides' average
        let heardThen = TakeAnchor(hostSeconds: 100, source: 0, speed: 1, sampleRate: 48_000)
        let recording = recorder.stop(
            anchor: heardThen, inputLatency: 0, outputLatency: 0, songRate: 48_000,
            pitch: .asRecorded)
        let take = try #require(recording).take()
        #expect(take.samples.count == frames)
        #expect(abs(take.samples[frames / 2] - 0.35) < 0.000_1)
    }

    /// Hands `receive` `frames` of two inputs held at `sides`, laid out as
    /// `layout` says, heard at `time`.
    private nonisolated static func hand(
        _ frames: Int, of sides: (Float, Float), laidOut layout: Layout,
        to receive: AVAudioSinkNodeReceiverBlock, at time: inout AudioTimeStamp
    ) {
        switch layout {
        case .bufferEach:
            var left = [Float](repeating: sides.0, count: frames)
            var right = [Float](repeating: sides.1, count: frames)
            left.withUnsafeMutableBufferPointer { left in
                right.withUnsafeMutableBufferPointer { right in
                    let list = AudioBufferList.allocate(maximumBuffers: 2)
                    defer { free(list.unsafeMutablePointer) }
                    list[0] = AudioBuffer(
                        mNumberChannels: 1, mDataByteSize: UInt32(frames * 4),
                        mData: left.baseAddress)
                    list[1] = AudioBuffer(
                        mNumberChannels: 1, mDataByteSize: UInt32(frames * 4),
                        mData: right.baseAddress)
                    _ = receive(&time, AVAudioFrameCount(frames), list.unsafePointer)
                }
            }
        case .interleaved:
            var both = (0..<frames).flatMap { _ in [sides.0, sides.1] }
            both.withUnsafeMutableBufferPointer { both in
                var list = AudioBufferList(
                    mNumberBuffers: 1,
                    mBuffers: AudioBuffer(
                        mNumberChannels: 2, mDataByteSize: UInt32(both.count * 4),
                        mData: both.baseAddress))
                _ = receive(&time, AVAudioFrameCount(frames), &list)
            }
        }
    }
}
