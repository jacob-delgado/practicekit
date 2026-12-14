import AVFoundation

/// A kind of audio file PracticeKit writes.
public enum AudioFileFormat: String, CaseIterable, Sendable {
    /// AAC at 256 kbit/s in an M4A, the script's default: small, plays almost anywhere.
    case aac
    /// Apple Lossless, 24-bit, in an M4A.
    case alac
    /// FLAC, 24-bit.
    case flac
    /// WAV, 24-bit integer.
    case wav
    /// MP3 at LAME's top VBR quality; written by Pipeline's MP3Encoder, as
    /// Core Audio cannot encode MP3.
    case mp3

    /// The file name extension.
    public var fileExtension: String {
        switch self {
        case .aac, .alac: "m4a"
        case .flac: "flac"
        case .wav: "wav"
        case .mp3: "mp3"
        }
    }

    /// Whether the file can carry a title, album and artwork.
    public var carriesTags: Bool { fileExtension == "m4a" }

    /// The Core Audio stream description for `channels` at `sampleRate`.
    func streamDescription(channels: Int, sampleRate: Double) -> AudioStreamBasicDescription {
        // Compressed formats carry their bit depth in the format flags: the
        // settings-dictionary keys alone make Core Audio write an empty,
        // unreadable FLAC file.
        var description = AudioStreamBasicDescription()
        description.mSampleRate = sampleRate
        description.mChannelsPerFrame = UInt32(channels)
        switch self {
        case .aac:
            description.mFormatID = kAudioFormatMPEG4AAC
            description.mFramesPerPacket = 1024
        case .alac:
            description.mFormatID = kAudioFormatAppleLossless
            description.mFormatFlags = kAppleLosslessFormatFlag_24BitSourceData
            description.mFramesPerPacket = 4096
        case .flac:
            description.mFormatID = kAudioFormatFLAC
            description.mFormatFlags = kAppleLosslessFormatFlag_24BitSourceData
            description.mFramesPerPacket = 4096
        case .wav:
            description.mFormatID = kAudioFormatLinearPCM
            description.mFormatFlags =
                kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked
            description.mBitsPerChannel = 24
            description.mBytesPerFrame = UInt32(3 * channels)
            description.mBytesPerPacket = description.mBytesPerFrame
            description.mFramesPerPacket = 1
        case .mp3:
            description.mFormatID = kAudioFormatMPEGLayer3
            description.mFramesPerPacket = 1152
        }
        return description
    }
}

extension AudioFile {
    /// Why audio could not be written.
    public enum WriteFailure: Error, Equatable {
        /// The audio could not be described or buffered in that format.
        case unsupported
    }

    /// Writes `audio` to `url` in `format`. Note that Core Audio drops a FLAC
    /// or ALAC file shorter than one packet (about 0.1 s).
    public static func write(_ audio: AudioSamples, to url: URL, as format: AudioFileFormat) throws
    {
        // Core Audio decodes MP3 but cannot encode it; Pipeline's MP3Encoder
        // writes it with LAME.
        guard format != .mp3 else { throw WriteFailure.unsupported }
        var description = format.streamDescription(
            channels: audio.channels.count, sampleRate: audio.sampleRate)
        guard let fileFormat = AVAudioFormat(streamDescription: &description) else {
            throw WriteFailure.unsupported
        }
        var settings = fileFormat.settings
        if format == .aac { settings[AVEncoderBitRateKey] = 256_000 }
        let file = try AVAudioFile(
            forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false
        )
        let frames = AVAudioFrameCount(audio.frameCount)
        guard
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames),
            let data = buffer.floatChannelData
        else { throw WriteFailure.unsupported }
        buffer.frameLength = frames
        for (index, channel) in audio.channels.enumerated() {
            channel.withUnsafeBufferPointer { source in
                guard let base = source.baseAddress else { return }
                data[index].update(from: base, count: channel.count)
            }
        }
        try file.write(from: buffer)
        file.close()
    }
}
