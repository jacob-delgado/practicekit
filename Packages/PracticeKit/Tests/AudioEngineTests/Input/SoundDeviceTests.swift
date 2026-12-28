import AudioEngine
import CoreAudio
import Testing

/// The Mac's input is read from Core Audio, which tells of its change:
/// an interface's inputs are counted over all its streams, as some give
/// each input a stream of its own.
struct SoundDeviceTests {
    @Test(arguments: [([UInt32(1)], 1), ([2], 2), ([1, 1], 2), ([2, 2], 4)])
    func anInputCountsTheChannelsOfAllItsStreams(channels: [UInt32], inputs: Int) {
        // Arrange
        let streams = channels.map {
            AudioBuffer(mNumberChannels: $0, mDataByteSize: 0, mData: nil)
        }

        // Act
        let count = SoundDevice.inputCount(of: streams)

        // Assert
        #expect(count == inputs)
    }
}
