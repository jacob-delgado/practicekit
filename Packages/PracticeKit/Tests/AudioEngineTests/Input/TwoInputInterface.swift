@preconcurrency import AVFoundation
import Testing

/// An engine rendering offline whose input is a two-input interface: a
/// guitar, a steady 220 Hz at half scale, in one input and silence in
/// the other, as a Focusrite 2i2 with the guitar in its second jack; or
/// a stereo pedal's two sides, the same 220 Hz at a level each.
@MainActor
final class TwoInputInterface {
    let engine = AVAudioEngine()
    private let fed: AVAudioPCMBuffer
    private static let frames: AVAudioFrameCount = 4_800

    /// The interface, the guitar in input `guitarIn` (0 for input 1).
    convenience init(guitarIn: Int) throws {
        try self.init(input1: guitarIn == 0 ? 0.5 : 0, input2: guitarIn == 1 ? 0.5 : 0)
    }

    /// The interface, the 220 Hz at peak level `input1` in input 1 and
    /// `input2` in input 2, in phase, as a stereo pedal plays a note.
    init(input1: Float, input2: Float) throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        fed = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: Self.frames))
        fed.frameLength = Self.frames
        let channels = try #require(fed.floatChannelData)
        for frame in 0..<Int(Self.frames) {
            let note = Float(sin(2 * .pi * 220 * Double(frame) / 48_000))
            channels[0][frame] = input1 * note
            channels[1][frame] = input2 * note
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
