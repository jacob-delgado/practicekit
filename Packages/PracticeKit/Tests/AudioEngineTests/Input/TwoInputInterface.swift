@preconcurrency import AVFoundation
import Testing

/// An engine rendering offline whose input is a two-input interface: a
/// guitar, a steady 220 Hz at half scale, in one input and silence in
/// the other, as a Focusrite 2i2 with the guitar in its second jack.
@MainActor
final class TwoInputInterface {
    let engine = AVAudioEngine()
    private let fed: AVAudioPCMBuffer
    private static let frames: AVAudioFrameCount = 4_800

    /// The interface, the guitar in input `guitarIn` (0 for input 1).
    init(guitarIn: Int) throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        fed = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: Self.frames))
        fed.frameLength = Self.frames
        let channels = try #require(fed.floatChannelData)
        for frame in 0..<Int(Self.frames) {
            channels[0][frame] = 0
            channels[1][frame] = 0
            channels[guitarIn][frame] = Float(0.5 * sin(2 * .pi * 220 * Double(frame) / 48_000))
        }
        try engine.enableManualRenderingMode(
            .offline, format: format, maximumFrameCount: Self.frames)
        let list = UnsafePointer(fed.audioBufferList)
        #expect(engine.inputNode.setManualRenderingInputPCMFormat(format) { _ in list })
        try engine.connectNode(engine.inputNode, to: engine.mainMixerNode, format: format)
    }

    /// Half a second of the guitar played, a block at a time.
    func play() throws {
        let rendered = try #require(
            AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: Self.frames))
        for _ in 0..<5 { _ = try engine.renderOffline(Self.frames, to: rendered) }
    }
}
