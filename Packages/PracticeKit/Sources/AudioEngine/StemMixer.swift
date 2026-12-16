import Foundation
import Library
import PracticeVocabulary

/// One stereo stretch of a stem to read: equal-length left and right samples.
public struct StereoSource {
    /// Left samples.
    public let left: UnsafeBufferPointer<Float>
    /// Right samples (the same buffer as `left` for a mono stem).
    public let right: UnsafeBufferPointer<Float>

    /// A source over existing buffers; no copy is made.
    public init(left: UnsafeBufferPointer<Float>, right: UnsafeBufferPointer<Float>) {
        self.left = left
        self.right = right
    }

    /// Frames in the source.
    public var frames: Int { min(left.count, right.count) }
}

/// The stereo output a mix accumulates into.
public struct StereoDestination {
    /// Left output samples.
    public let left: UnsafeMutableBufferPointer<Float>
    /// Right output samples.
    public let right: UnsafeMutableBufferPointer<Float>

    /// A destination over existing buffers; no copy is made.
    public init(left: UnsafeMutableBufferPointer<Float>, right: UnsafeMutableBufferPointer<Float>) {
        self.left = left
        self.right = right
    }

    /// The same buffers from frame `frames` on; no copy is made.
    func dropping(_ frames: Int) -> StereoDestination {
        StereoDestination(
            left: UnsafeMutableBufferPointer(rebasing: left[frames...]),
            right: UnsafeMutableBufferPointer(rebasing: right[frames...]))
    }
}

/// Mixes the four stems into stereo according to ``MixSettings``.
public enum StemMixer {
    /// The equal-power fold of a stereo stem into one speaker: (L + R) / √2.
    static let foldGain = Float(1 / 2.0.squareRoot())

    /// Mixes `frames` frames of every stem into a new stereo buffer. Allocates;
    /// the render thread calls ``accumulate(_:into:gain:placement:)`` instead.
    public static func mix(
        _ stems: [Stem: [[Float]]], settings: MixSettings, frames: Int
    )
        -> [[Float]]
    {
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        left.withUnsafeMutableBufferPointer { leftOut in
            right.withUnsafeMutableBufferPointer { rightOut in
                let destination = StereoDestination(left: leftOut, right: rightOut)
                for stem in Stem.allCases {
                    guard let channels = stems[stem], let first = channels.first else { continue }
                    let second = channels.count > 1 ? channels[1] : first
                    first.withUnsafeBufferPointer { leftIn in
                        second.withUnsafeBufferPointer { rightIn in
                            accumulate(
                                StereoSource(left: leftIn, right: rightIn), into: destination,
                                gain: settings.effectiveGain(of: stem),
                                placement: settings[stem].placement)
                        }
                    }
                }
            }
        }
        return [left, right]
    }

    /// Adds one stem's frames into the destination at its gain and placement.
    /// Allocation-free: safe on the render thread.
    public static func accumulate(
        _ source: StereoSource, into destination: StereoDestination, gain: Float,
        placement: Placement
    ) {
        guard gain != 0 else { return }
        for frame in 0..<min(source.frames, destination.left.count, destination.right.count) {
            let (left, right) = (source.left[frame] * gain, source.right[frame] * gain)
            switch placement {
            case .center:
                destination.left[frame] += left
                destination.right[frame] += right
            case .left:
                destination.left[frame] += (left + right) * foldGain
            case .right:
                destination.right[frame] += (left + right) * foldGain
            }
        }
    }
}
