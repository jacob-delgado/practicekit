import AVFoundation
import Foundation

/// Why a song file may separate less cleanly than it could. Demucs runs at
/// 44.1 kHz and the separator resamples anything else, so 48 or 96 kHz files
/// are fine; what hurts is detail that is missing before separation starts.
public enum SourceConcern: Equatable, Sendable {
    /// Recorded below 44.1 kHz: the top of the sound is missing.
    case lowSampleRate(hertz: Int)
    /// Compressed hard: detail is lost and codec artifacts added.
    case lowBitRate(kilobitsPerSecond: Int, format: String)
    /// One channel: no stereo placement to help tell instruments apart.
    case mono

    /// The sentence the import screen shows.
    public var explanation: String {
        switch self {
        case .lowSampleRate:
            // Of the file: its rate isn't always the recording's.
            "This file is saved at less than CD quality, so the instruments may separate less cleanly."
        case .lowBitRate(_, let format):
            "This \(format) is saved at a low quality, so a little of each instrument may be heard in the others. A higher-quality copy separates better."
        case .mono:
            "A mono recording gives fewer clues to tell instruments apart, so they may separate less cleanly."
        }
    }
}

/// Checks a song file for what limits separation quality.
public enum SourceQuality {
    /// Lossy files at or above this rate separate as well as lossless ones.
    public static let goodBitRate = 192
    /// The model's own rate; files below it are missing their top end.
    public static let modelSampleRate = 44_100

    /// The concerns about `file`, none for a good source or an unreadable one
    /// (import reports that itself).
    public static func concerns(about file: URL) async -> [SourceConcern] {
        let track: AVAssetTrack
        let stream: AudioStreamBasicDescription
        do {
            guard
                let audio = try await AVURLAsset(url: file).loadTracks(withMediaType: .audio).first,
                let description = try await audio.load(.formatDescriptions).first,
                let basic = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee
            else { return [] }
            (track, stream) = (audio, basic)
        } catch {
            return []  // Unreadable: the import says so itself.
        }
        var concerns: [SourceConcern] = []
        let rate = Int(stream.mSampleRate)
        if rate > 0, rate < modelSampleRate { concerns.append(.lowSampleRate(hertz: rate)) }
        if let format = lossyName(stream.mFormatID), let bits = await dataRate(of: track) {
            let kilobits = Int((Double(bits) / 1_000).rounded())
            if kilobits > 0, kilobits < goodBitRate {
                concerns.append(.lowBitRate(kilobitsPerSecond: kilobits, format: format))
            }
        }
        if stream.mChannelsPerFrame == 1 { concerns.append(.mono) }
        return concerns
    }

    /// The track's bits per second, or nil when it can't be read: then
    /// there is nothing to say about it, rather than a guess.
    private static func dataRate(of track: AVAssetTrack) async -> Float? {
        do {
            return try await track.load(.estimatedDataRate)
        } catch {
            return nil
        }
    }

    private static func lossyName(_ format: AudioFormatID) -> String? {
        switch format {
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2: "AAC file"
        case kAudioFormatMPEGLayer3: "MP3"
        default: nil
        }
    }
}
