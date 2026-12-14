import AVFoundation
import Audio
import Foundation
import Library
import Pipeline
import Synchronization

/// Splits a song into four quieter copies of itself, counting its calls.
final class FakeSeparator: StemSeparating {
    private let calls = Mutex(0)
    private let failure: (any Error)?

    init(failing failure: (any Error)? = nil) {
        self.failure = failure
    }

    var callCount: Int { calls.withLock { $0 } }

    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        calls.withLock { $0 += 1 }
        if let failure { throw failure }
        progress(0.5)
        progress(1)
        let quarter = audio.channels.map { $0.map { $0 / 4 } }
        return Dictionary(
            uniqueKeysWithValues: Stem.allCases.map {
                ($0, AudioSamples(channels: quarter, sampleRate: audio.sampleRate))
            })
    }
}

/// Separates as ``FakeSeparator`` does once let go: until then, the
/// import it serves waits midway, as through a minutes-long separation.
/// Stopped, it ends with `stoppedFailure`, as Core AI may end a run
/// cancelled with an error of its own, or else as let go.
final class HeldSeparator: StemSeparating {
    private let started = AsyncStream<Void>.makeStream()
    private let release = AsyncStream<Void>.makeStream()
    private let stoppedFailure: (any Error & Sendable)?

    init(failingWhenStopped stoppedFailure: (any Error & Sendable)? = nil) {
        self.stoppedFailure = stoppedFailure
    }

    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        started.continuation.yield()
        for await _ in release.stream { break }
        if Task.isCancelled, let stoppedFailure { throw stoppedFailure }
        return try await FakeSeparator().separate(audio, progress: progress)
    }

    /// Returns once a separation has begun.
    func untilStarted() async {
        for await _ in started.stream { return }
    }

    /// Lets the separation held finish.
    func letGo() {
        release.continuation.yield()
    }
}

/// A throwaway folder for one test, removed when the test's `defer` runs.
struct Workspace {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(
            path: "PipelineTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    var library: LibraryLocation { LibraryLocation(folder: url.appending(path: "Library")) }

    /// Writes `seconds` of a 220 Hz tone with a click every half second
    /// (120 BPM) as a WAV file named `name`, in the workspace's `folder`.
    func writeSong(
        named name: String, in folder: String = "Downloads", seconds: Int = 2
    ) throws
        -> URL
    {
        let file = url.appending(path: "\(folder)/\(name)")
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let rate = 44_100.0
        let frames = Int(rate) * seconds
        let samples = (0..<frames).map { index -> Float in
            let tone = 0.2 * sin(Float(index) * 2 * .pi * 220 / Float(rate))
            return index % Int(rate / 2) < 200 ? 0.8 : tone
        }
        let format = try requireFormat(rate)
        let output = try AVAudioFile(forWriting: file, settings: format.settings)
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
            let channels = buffer.floatChannelData
        else { throw CocoaError(.fileWriteUnknown) }
        buffer.frameLength = AVAudioFrameCount(frames)
        for channel in 0..<2 {
            for (index, sample) in samples.enumerated() { channels[channel][index] = sample }
        }
        try output.write(from: buffer)
        return file
    }

    /// Writes the tone as an M4A carrying `title`, `artist` and `artwork`,
    /// the way a purchased or ripped song does.
    func writeTaggedSong(
        named name: String, title: String, artist: String, artwork: Data
    ) async throws -> URL {
        let wav = try writeSong(named: "\(UUID().uuidString).wav")
        let file = url.appending(path: "Downloads/\(name)")
        guard
            let session = AVAssetExportSession(
                asset: AVURLAsset(url: wav), presetName: AVAssetExportPresetAppleM4A)
        else { throw CocoaError(.fileWriteUnknown) }
        session.metadata = [
            Self.item(.commonIdentifierTitle, title as NSString),
            Self.item(.commonIdentifierArtist, artist as NSString),
            Self.item(.commonIdentifierArtwork, artwork as NSData),
        ]
        try await session.export(to: file, as: .m4a)
        return file
    }

    /// Writes the tone as the sound of a one-second movie named `name`.
    func writeMovie(named name: String) async throws -> URL {
        let wav = try writeSong(named: "\(UUID().uuidString).wav")
        let file = url.appending(path: "Downloads/\(name)")
        try await TestMovie.make(audioFrom: wav, at: file)
        return file
    }

    private static func item(
        _ identifier: AVMetadataIdentifier, _ value: any NSCopying & NSObjectProtocol
    ) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.value = value
        return item
    }

    private func requireFormat(_ rate: Double) throws -> AVAudioFormat {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return format
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
