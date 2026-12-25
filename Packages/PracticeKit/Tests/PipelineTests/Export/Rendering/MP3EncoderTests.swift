import AVFoundation
import Audio
import CLAME
import Darwin
import Foundation
import Pipeline
import Testing

struct MP3EncoderTests {
    private static func file() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "MP3-\(UUID().uuidString).mp3")
    }

    /// Two seconds of A440 in stereo at 44.1 kHz.
    private static let tone: AudioSamples = {
        let samples = (0..<88_200).map {
            Float(0.5 * sin(2 * Double.pi * 440 * Double($0) / 44_100))
        }
        return AudioSamples(channels: [samples, samples], sampleRate: 44_100)
    }()

    @Test func anMP3PlaysBackAsTheSameLengthAndPitch() throws {
        // Arrange
        let url = Self.file()
        defer { try? FileManager.default.removeItem(at: url) }

        // Act
        try MP3Encoder.write(Self.tone, to: url, tags: MP3Encoder.Tags(title: "Tone"))
        let decoded = try AudioFile.load(url)

        // Assert: within one MP3 frame of two seconds, and still 440 Hz
        let left = try #require(decoded.channels.first)
        #expect(abs(Double(left.count) / decoded.sampleRate - 2) < 0.06)
        let middle = left[22_050..<66_150]
        let rises = zip(middle, middle.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
        #expect(abs(rises - 440) <= 3)
    }

    @Test func anMP3CarriesItsTitleArtistAlbumAndArtwork() async throws {
        // Arrange: a tiny PNG for the cover
        let url = Self.file()
        defer { try? FileManager.default.removeItem(at: url) }
        let png = Data(
            base64Encoded:
                "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
        )
        let tags = MP3Encoder.Tags(
            title: "Song A (Practice)", artist: "The Band", album: "Album (Practice Tracks)",
            artwork: png)

        // Act
        try MP3Encoder.write(Self.tone, to: url, tags: tags)
        let metadata = try await AVURLAsset(url: url).load(.commonMetadata)

        // Assert
        func string(_ key: AVMetadataKey) async -> String? {
            try? await metadata.first { $0.commonKey == key }?.load(.stringValue)
        }
        #expect(await string(.commonKeyTitle) == "Song A (Practice)")
        #expect(await string(.commonKeyArtist) == "The Band")
        #expect(await string(.commonKeyAlbumName) == "Album (Practice Tracks)")
        #expect(metadata.contains { $0.commonKey == .commonKeyArtwork })
    }

    /// LAME takes cover art only as JPEG, PNG or GIF; refused, the MP3
    /// isn't written without it unsaid.
    @Test func artworkLAMERefusesThrowsAndWritesNothing() {
        // Arrange: the first bytes of a TIFF
        let url = Self.file()
        defer { try? FileManager.default.removeItem(at: url) }
        let tiff = Data([0x4D, 0x4D, 0x00, 0x2A, 0, 0, 0, 8])

        // Act & Assert
        #expect(throws: MP3Encoder.Failure.artworkRefused) {
            try MP3Encoder.write(Self.tone, to: url, tags: MP3Encoder.Tags(artwork: tiff))
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test(arguments: [0, 0.5, -44_100, 1e12])
    func aSampleRateLAMECantTakeThrowsAndWritesNothing(sampleRate: Double) {
        // Arrange
        let url = Self.file()
        defer { try? FileManager.default.removeItem(at: url) }
        let audio = AudioSamples(channels: Self.tone.channels, sampleRate: sampleRate)

        // Act & Assert
        #expect(throws: MP3Encoder.Failure.encodingFailed) {
            try MP3Encoder.write(audio, to: url, tags: MP3Encoder.Tags())
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test(arguments: [0, 3])
    func channelsLAMECantTakeThrowAndWriteNothing(channelCount: Int) {
        // Arrange
        let url = Self.file()
        defer { try? FileManager.default.removeItem(at: url) }
        let audio = AudioSamples(
            channels: Array(repeating: Self.tone.channels[0], count: channelCount),
            sampleRate: 44_100)

        // Act & Assert
        #expect(throws: MP3Encoder.Failure.encodingFailed) {
            try MP3Encoder.write(audio, to: url, tags: MP3Encoder.Tags())
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func lameIsALibraryOfItsOwnNeverLinkedIntoTheTests() throws {
        // Arrange: the first of LAME's functions the encoder calls
        let initialize: @convention(c) () -> OpaquePointer? = lame_init
        var image = Dl_info()

        // Act
        let found = dladdr(unsafeBitCast(initialize, to: UnsafeRawPointer.self), &image)

        // Assert: in LAME's own dynamic library, as SwiftPM (libLAME.dylib)
        // or Xcode (LAME.framework) builds it, not copied into these tests
        try #require(found != 0)
        let library = String(cString: try #require(image.dli_fname))
        #expect(
            library.hasSuffix("/libLAME.dylib")
                || library.hasSuffix("/LAME.framework/Versions/A/LAME"), "\(library)")
    }
}
