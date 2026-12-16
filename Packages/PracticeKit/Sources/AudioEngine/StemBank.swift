import Audio
import Library
import PracticeVocabulary

/// The four stems decoded into memory as raw stereo buffers, which the render
/// thread can read without touching reference counts or allocating.
final class StemBank {
    private let left: [UnsafeMutableBufferPointer<Float>]
    private let right: [UnsafeMutableBufferPointer<Float>]
    let frames: Int

    /// Copies the stems; a mono stem plays on both sides. Nil when a stem is
    /// missing or the stems differ in length or rate.
    init?(_ stems: [Stem: AudioSamples]) {
        let buffers = Stem.allCases.compactMap { stems[$0] }
        guard buffers.count == Stem.allCases.count, let first = buffers.first,
            buffers.allSatisfy({
                $0.frameCount == first.frameCount && $0.sampleRate == first.sampleRate
                    && !$0.channels.isEmpty
            })
        else { return nil }
        frames = first.frameCount
        left = buffers.map { Self.copy($0.channels[0]) }
        right = buffers.map { Self.copy($0.channels.count > 1 ? $0.channels[1] : $0.channels[0]) }
    }

    deinit {
        (left + right).forEach { $0.deallocate() }
    }

    /// One stem's frames in `range`, without copying.
    func source(_ stem: Stem, _ range: Range<Int>) -> StereoSource {
        let index = Stem.allCases.firstIndex(of: stem) ?? 0
        return StereoSource(
            left: UnsafeBufferPointer(rebasing: left[index][range]),
            right: UnsafeBufferPointer(rebasing: right[index][range]))
    }

    private static func copy(_ samples: [Float]) -> UnsafeMutableBufferPointer<Float> {
        let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: samples.count)
        _ = buffer.initialize(from: samples)
        return buffer
    }
}
