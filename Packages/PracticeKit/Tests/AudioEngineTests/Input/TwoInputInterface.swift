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

    /// The loudest sample the engine played on each side.
    struct Played {
        let left: Float
        let right: Float
    }

    /// Half a second of the guitar played, a block at a time: the loudest
    /// the engine played of it on each side.
    @discardableResult
    func play() throws -> Played {
        let rendered = try #require(
            AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: Self.frames))
        var left: Float = 0
        var right: Float = 0
        for _ in 0..<5 {
            _ = try engine.renderOffline(Self.frames, to: rendered)
            let sides = try #require(rendered.floatChannelData)
            for frame in 0..<Int(rendered.frameLength) {
                left = max(left, abs(sides[0][frame]))
                right = max(right, abs(sides[1][frame]))
            }
        }
        return Played(left: left, right: right)
    }
}
