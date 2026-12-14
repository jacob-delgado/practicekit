import AVFoundation
import Foundation
import Pipeline
import Testing

struct SourceQualityTests {
    private static func tone(
        rate: Double, channels: AVAudioChannelCount, seconds: Double = 2,
        settings extra: [String: Any] = [:],
        noise: Bool = false, name: String
    ) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "SourceQuality-\(UUID().uuidString)-\(name)")
        let format = try #require(
            AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels))
        let frames = AVAudioFrameCount(seconds * rate)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        let data = try #require(buffer.floatChannelData)
        for channel in 0..<Int(channels) {
            for frame in 0..<Int(frames) {
                data[channel][frame] =
                    noise
                    ? Float.random(in: -0.3...0.3)
                    : 0.3 * sin(2 * .pi * 440 * Float(frame) / Float(rate))
            }
        }
        var settings = format.settings
        settings.merge(extra) { $1 }
        try AVAudioFile(forWriting: url, settings: settings).write(from: buffer)
        return url
    }

    @Test(arguments: [44_100.0, 48_000.0, 96_000.0])
    func aStereoFileAtCDRateOrAboveIsFine(rate: Double) async throws {
        // Arrange
        let file = try Self.tone(rate: rate, channels: 2, name: "good.wav")
        defer { try? FileManager.default.removeItem(at: file) }

        // Act
        let concerns = await SourceQuality.concerns(about: file)

        // Assert
        #expect(concerns.isEmpty)
    }

    @Test func belowCDRateIsFlagged() async throws {
        // Arrange
        let file = try Self.tone(rate: 22_050, channels: 2, name: "low.wav")
        defer { try? FileManager.default.removeItem(at: file) }

        // Act
        let concerns = await SourceQuality.concerns(about: file)

        // Assert
        #expect(concerns == [.lowSampleRate(hertz: 22_050)])
    }

    @Test func monoIsFlagged() async throws {
        // Arrange
        let file = try Self.tone(rate: 44_100, channels: 1, name: "mono.wav")
        defer { try? FileManager.default.removeItem(at: file) }

        // Act
        let concerns = await SourceQuality.concerns(about: file)

        // Assert
        #expect(concerns == [.mono])
    }

    @Test func aLowBitRateAACIsFlaggedAndAHighOneIsNot() async throws {
        // Arrange: noise, which like music uses the bit rate it is given (a
        // pure tone compresses far below it)
        let aac: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC]
        var low = aac
        low[AVEncoderBitRateKey] = 64_000
        var high = aac
        high[AVEncoderBitRateKey] = 256_000
        let lowFile = try Self.tone(
            rate: 44_100, channels: 2, seconds: 5, settings: low, noise: true, name: "low.m4a")
        let highFile = try Self.tone(
            rate: 44_100, channels: 2, seconds: 5, settings: high, noise: true, name: "high.m4a")
        defer {
            try? FileManager.default.removeItem(at: lowFile)
            try? FileManager.default.removeItem(at: highFile)
        }

        // Act
        let lowConcerns = await SourceQuality.concerns(about: lowFile)
        let highConcerns = await SourceQuality.concerns(about: highFile)

        // Assert
        guard case .lowBitRate(let rate, let format) = lowConcerns.first else {
            Issue.record("expected a low bit rate, got \(lowConcerns)")
            return
        }
        #expect(rate < 100 && format == "AAC file")
        #expect(highConcerns.isEmpty)
    }
}
