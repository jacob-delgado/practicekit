import AVFoundation
import Audio
import Testing

struct AudioFileTests {
    private func writeWAV(_ channels: [[Float]], sampleRate: Double) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "AudioFileTests-\(UUID().uuidString).wav")
        let format = try #require(
            AVAudioFormat(
                standardFormatWithSampleRate: sampleRate,
                channels: AVAudioChannelCount(channels.count)))
        let buffer = try #require(
            AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(channels[0].count))
        )
        buffer.frameLength = AVAudioFrameCount(channels[0].count)
        for (index, channel) in channels.enumerated() {
            let data = try #require(buffer.floatChannelData)
            channel.withUnsafeBufferPointer { source in
                guard let base = source.baseAddress else { return }
                data[index].update(from: base, count: channel.count)
            }
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
        return url
    }

    @Test func loadsEveryChannelAndTheSampleRate() throws {
        // Arrange
        let left: [Float] = [0, 0.25, -0.5, 1]
        let right: [Float] = [0.1, 0.2, 0.3, 0.4]
        let url = try writeWAV([left, right], sampleRate: 22_050)
        defer { try? FileManager.default.removeItem(at: url) }

        // Act
        let buffer = try AudioFile.load(url)

        // Assert
        #expect(buffer.sampleRate == 22_050)
        #expect(buffer.channels.count == 2)
        #expect(buffer.channels[0] == left)
        #expect(buffer.channels[1] == right)
    }

    @Test func aMissingFileIsAnError() {
        // Arrange
        let missing = URL(filePath: "/nonexistent/stem.flac")

        // Act & Assert
        #expect(throws: (any Error).self) { try AudioFile.load(missing) }
    }
}
