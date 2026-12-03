import AVFoundation

/// Reads whole audio files into memory.
public enum AudioFile {
    /// Why a file could not be read.
    public enum Failure: Error, Equatable {
        /// The decoder produced no float samples (an unsupported format).
        case unreadable
    }

    /// Decodes every channel of a file (WAV, FLAC, AIFF, M4A, MP3, or the
    /// sound of a MOV or MP4 video) to 32-bit float at the file's own sample
    /// rate.
    public static func load(_ url: URL) throws -> AudioSamples {
        let file = try AVAudioFile(
            forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))
        else { throw Failure.unreadable }
        try file.read(into: buffer)
        guard let data = buffer.floatChannelData else { throw Failure.unreadable }
        let frames = Int(buffer.frameLength)
        let channels = (0..<Int(format.channelCount)).map {
            Array(UnsafeBufferPointer(start: data[$0], count: frames))
        }
        return AudioSamples(channels: channels, sampleRate: format.sampleRate)
    }
}
