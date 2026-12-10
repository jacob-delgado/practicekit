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

    @Test func aFilesLengthIsReadFromItsHeader() throws {
        // Arrange: two and a half seconds at 8 kHz
        let url = try writeWAV([[Float](repeating: 0.1, count: 20_000)], sampleRate: 8_000)
        defer { try? FileManager.default.removeItem(at: url) }

        // Act
        let seconds = try AudioFile.durationSeconds(of: url)

        // Assert
        #expect(seconds == 2.5)
    }

    @Test func aMissingFileIsAnError() {
        // Arrange
        let missing = URL(filePath: "/nonexistent/stem.flac")

        // Act & Assert
        #expect(throws: (any Error).self) { try AudioFile.load(missing) }
    }
}

struct AudioFileWriteTests {
    private static func tone(seconds: Double = 1) -> AudioSamples {
        let wave = (0..<Int(44_100 * seconds)).map { index -> Float in
            let phase = 2 * Float.pi * 440 * Float(index) / 44_100
            return 0.5 * sin(phase)
        }
        return AudioSamples(channels: [wave, wave.map { -$0 }], sampleRate: 44_100)
    }

    @Test(arguments: [AudioFileFormat.flac, .alac, .wav])
    func losslessFormatsReadBackWithin24BitPrecision(format: AudioFileFormat) throws {
        // Arrange
        let url = FileManager.default.temporaryDirectory
            .appending(path: "AudioFileWriteTests-\(UUID().uuidString).\(format.fileExtension)")
        defer { try? FileManager.default.removeItem(at: url) }
        let audio = Self.tone()

        // Act
        try AudioFile.write(audio, to: url, as: format)

        // Assert
        let back = try AudioFile.load(url)
        #expect(back.frameCount == audio.frameCount)
        #expect(zip(back.channels[1], audio.channels[1]).allSatisfy { abs($0 - $1) < 1e-6 })
    }

    @Test func aacKeepsTheLengthAndRoughlyTheLevel() throws {
        // Arrange
        let url = FileManager.default.temporaryDirectory
            .appending(path: "AudioFileWriteTests-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: url) }

        // Act
        try AudioFile.write(Self.tone(), to: url, as: .aac)

        // Assert
        let back = try AudioFile.load(url)
        #expect(abs(back.frameCount - 44_100) < 2_048)
        let peak = back.channels[0].map(abs).max() ?? 0
        #expect(abs(peak - 0.5) < 0.05)
    }
}
