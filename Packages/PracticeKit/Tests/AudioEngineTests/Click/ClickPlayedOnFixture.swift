import Audio
import AudioEngine
import Library
import PracticeVocabulary

/// Ten seconds of silent stems with a beat every half second, rendered
/// block by block: for the click played on over the paused song, and
/// Play over it.
enum ClickPlayedOnFixture {
    /// Frames a second.
    static let rate = 44_100.0
    /// Frames a block.
    static let block = 512
    /// A beat every half second, 120 BPM, from a quarter second in.
    static let beats = Array(stride(from: 11_025, to: 441_000, by: 22_050))

    /// A renderer over ten seconds of silent stems with ``beats``.
    static func renderer() throws -> PracticeRenderer {
        let silence = [Float](repeating: 0, count: Int(10 * rate))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        let renderer = try PracticeRenderer(stems: stems)
        renderer.use(BeatList(frames: beats))
        return renderer
    }

    /// Paused at `frame`, the song's click on, at `speed`.
    static func paused(at frame: Int, speed: Double = 1) -> PlaybackControl {
        var control = PlaybackControl()
        control.speed = speed
        control.clickVolume = 1
        control.seek = SeekRequest(frame: frame, generation: 1)
        return control
    }

    /// The left channel of `blocks` blocks under `control`.
    static func render(
        _ renderer: PracticeRenderer, _ control: PlaybackControl, blocks: Int
    ) -> [Float] {
        var left = [Float](repeating: 0, count: block)
        var right = [Float](repeating: 0, count: block)
        var output: [Float] = []
        for _ in 0..<blocks {
            left.withUnsafeMutableBufferPointer { leftOut in
                right.withUnsafeMutableBufferPointer { rightOut in
                    renderer.render(
                        control, into: StereoDestination(left: leftOut, right: rightOut))
                }
            }
            output += left
        }
        return output
    }
}
