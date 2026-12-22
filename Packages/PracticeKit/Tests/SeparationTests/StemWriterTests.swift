import Audio
import Foundation
import Library
import PracticeVocabulary
import Separation
import Testing

struct StemWriterTests {
    private static func sine(peak: Float, frames: Int = 44_100) -> AudioSamples {
        let wave = (0..<frames).map { peak * sin(Float($0) * 2 * .pi * 440 / 44_100) }
        return AudioSamples(channels: [wave, wave], sampleRate: 44_100)
    }

    private static func stems(loudest peak: Float) -> [Stem: AudioSamples] {
        [
            .drums: sine(peak: 0.3), .bass: sine(peak: 0.3), .other: sine(peak: peak),
            .vocals: sine(peak: 0.2),
        ]
    }

    private static func makeFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "StemWriterTests-\(UUID().uuidString)/stems")
    }

    @Test func loudStemsAreScaledToHalfADecibelBelowFullScaleAndReadBackAsWritten() throws {
        // Arrange
        let folder = Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let stems = Self.stems(loudest: 1.5)

        // Act
        let gain = try StemWriter.write(stems, to: folder)

        // Assert
        let found = try #require(try StemFiles.find(in: folder))
        #expect(gain.value < -4 && gain.value > -4.1)
        #expect(found.storedGain == gain)
        let other = try AudioFile.load(found.url(for: .other))
        let restored =
            (other.channels[0].map(abs).max() ?? 0) * Float(pow(10, -found.gainToUndo.value / 20))
        #expect(abs(restored - 1.5) < 0.001)
    }

    /// Each of the four keeps the gain in its own tags, ReplayGain-style
    /// under PracticeKit's own name, so it goes wherever the tracks go:
    /// a library's stems are read by this name and form.
    @Test func everyStemKeepsTheGainInItsTags() throws {
        // Arrange
        let folder = Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }

        // Act
        let gain = try StemWriter.write(Self.stems(loudest: 1.5), to: folder)

        // Assert
        let tags = try Stem.allCases.map {
            try FLACComments.value(
                of: "PRACTICEKIT_STORED_GAIN", in: folder.appending(path: "\($0.rawValue).flac"))
        }
        #expect(tags == Array(repeating: String(format: "%.3f dB", gain.value), count: 4))
        #expect(gain != Decibels(0))
    }

    @Test func quietStemsAreStoredUnscaled() throws {
        // Arrange
        let folder = Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }

        // Act
        let gain = try StemWriter.write(Self.stems(loudest: 0.5), to: folder)

        // Assert
        #expect(gain == Decibels(0))
        #expect(StemFiles.isComplete(folder))
    }

    @Test func theFourStemsAloneAreLeft() throws {
        // Arrange
        let folder = Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }

        // Act
        _ = try StemWriter.write(Self.stems(loudest: 0.5), to: folder)

        // Assert
        let names = try FileManager.default.contentsOfDirectory(
            atPath: folder.path(percentEncoded: false))
        #expect(
            names.sorted() == [
                "bass.flac", "drums.flac", "other.flac", "vocals.flac",
            ])
    }

    @Test func aMissingStemIsRefused() throws {
        // Arrange
        let folder = Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        var stems = Self.stems(loudest: 0.5)
        stems[.vocals] = nil

        // Act & Assert
        #expect(throws: StemWriter.Failure.missingStem(.vocals)) {
            _ = try StemWriter.write(stems, to: folder)
        }
    }
}
