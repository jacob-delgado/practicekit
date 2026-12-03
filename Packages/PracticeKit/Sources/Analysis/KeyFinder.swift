import Accelerate
import Audio

/// A song's key, as found from its sound.
public struct KeyEstimate: Equatable, Sendable {
    /// The tonic: 0 is C, 1 C♯, up to 11, B.
    public let tonic: Int
    /// Whether the key is minor.
    public let isMinor: Bool
    /// How much better the best key fits than the second best, 0 to 1: low
    /// means the guess is close.
    public let margin: Float
}

/// Finds a song's key with the Krumhansl–Schmuckler method: the song's
/// overall chord colors (chroma) are compared with the profile of every
/// major and minor key, and the best-correlated key wins.
public enum KeyFinder {
    /// How strongly each note belongs to C major and C minor, from a corpus
    /// of popular music (Albrecht and Shanahan, 2013); other keys are
    /// rotations. The older Krumhansl–Kessler profiles pick the V chord's key
    /// in rock, where V is everywhere.
    static let major: [Float] = [
        0.238, 0.006, 0.111, 0.006, 0.137, 0.094, 0.016, 0.214, 0.009, 0.080, 0.008, 0.081,
    ]
    static let minor: [Float] = [
        0.220, 0.006, 0.104, 0.123, 0.019, 0.103, 0.012, 0.214, 0.062, 0.022, 0.061, 0.052,
    ]

    /// The key of `audio` (best from the harmony: the bass and guitar
    /// stems), or nil when it has no pitched sound.
    public static func estimate(_ audio: AudioSamples) -> KeyEstimate? {
        let seconds = SectionFinder.chromaPerSecond(audio)
        guard let first = seconds.first else { return nil }
        let total = seconds.dropFirst().reduce(first) { vDSP.add($0, $1) }
        guard vDSP.sum(total) > 1e-6 else { return nil }
        var scores: [(key: KeyEstimate, score: Float)] = []
        for tonic in 0..<12 {
            for (isMinor, profile) in [(false, major), (true, minor)] {
                let rotated = (0..<12).map { profile[(($0 - tonic) % 12 + 12) % 12] }
                scores.append(
                    (
                        KeyEstimate(tonic: tonic, isMinor: isMinor, margin: 0),
                        correlation(total, rotated)
                    ))
            }
        }
        scores.sort { $0.score > $1.score }
        return KeyEstimate(
            tonic: scores[0].key.tonic, isMinor: scores[0].key.isMinor,
            margin: max(0, scores[0].score - scores[1].score))
    }

    private static func correlation(_ first: [Float], _ second: [Float]) -> Float {
        let left = vDSP.add(-vDSP.mean(first), first)
        let right = vDSP.add(-vDSP.mean(second), second)
        let denominator = (vDSP.sumOfSquares(left) * vDSP.sumOfSquares(right)).squareRoot()
        return denominator > 0 ? vDSP.dot(left, right) / denominator : 0
    }
}
