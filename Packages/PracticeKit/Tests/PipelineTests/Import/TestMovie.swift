import AVFoundation
import CoreVideo

/// Builds a real movie for tests: an H.264 picture track plus a sound track,
/// like a lesson video or a phone recording.
enum TestMovie {
    struct Failure: Error {}

    /// A one-second movie: a 64-pixel black H.264 picture and the audio of `wav`.
    static func make(audioFrom wav: URL, at destination: URL) async throws {
        let silent = destination.deletingLastPathComponent().appending(
            path: "\(UUID().uuidString)-picture.mov")
        defer { try? FileManager.default.removeItem(at: silent) }
        try await writePicture(to: silent)
        let composition = AVMutableComposition()
        let picture = AVURLAsset(url: silent), sound = AVURLAsset(url: wav)
        guard let videoSource = try await picture.loadTracks(withMediaType: .video).first,
            let audioSource = try await sound.loadTracks(withMediaType: .audio).first,
            let video = composition.addMutableTrack(
                withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
            let audio = composition.addMutableTrack(
                withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw Failure() }
        let range = CMTimeRange(start: .zero, duration: try await sound.load(.duration))
        try video.insertTimeRange(
            CMTimeRange(start: .zero, duration: try await picture.load(.duration)), of: videoSource,
            at: .zero)
        try audio.insertTimeRange(range, of: audioSource, at: .zero)
        guard
            let session = AVAssetExportSession(
                asset: composition, presetName: AVAssetExportPresetHighestQuality)
        else { throw Failure() }
        try await session.export(to: destination, as: .mov)
    }

    private static func writePicture(to url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64,
            ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<10 {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &buffer)
            guard let buffer else { throw Failure() }
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            adaptor.append(
                buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw Failure() }
    }
}
