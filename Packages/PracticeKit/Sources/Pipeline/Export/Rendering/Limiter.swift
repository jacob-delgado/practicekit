import Audio

/// A peak limiter for exported mixes: no sample of any channel ends above
/// the ceiling. Gain ramps down over a few milliseconds before a peak, so it
/// is already low when the peak arrives, and recovers slowly after, so the
/// limiting is not heard as a click or pumping.
public enum Limiter {
    /// How long the gain takes to come down before a peak.
    static let attackSeconds = 0.005
    /// How long it takes to recover fully after one.
    static let releaseSeconds = 0.05

    /// `audio` with every peak above `ceiling` (linear, full scale is 1)
    /// brought down to it.
    public static func limit(_ audio: AudioSamples, ceiling: Float) -> AudioSamples {
        let gain = gainCurve(for: audio, ceiling: ceiling)
        let channels = audio.channels.map { channel in
            zip(channel, gain).map { $0 * $1 }
        }
        return AudioSamples(channels: channels, sampleRate: audio.sampleRate)
    }

    private static func gainCurve(for audio: AudioSamples, ceiling: Float) -> [Float] {
        let frames = audio.frameCount
        var gain = [Float](repeating: 1, count: frames)
        for channel in audio.channels {
            for index in 0..<frames where abs(channel[index]) > ceiling {
                // One float step down, so rounding cannot land the product above.
                gain[index] = min(gain[index], (ceiling / abs(channel[index])).nextDown)
            }
        }
        // Each pass only ever lowers the gain, so it stays at or below what
        // every peak needs.
        let attackStep = Float(1 / max(1, attackSeconds * audio.sampleRate))
        let releaseStep = Float(1 / max(1, releaseSeconds * audio.sampleRate))
        if frames > 1 {
            for index in stride(from: frames - 2, through: 0, by: -1) {
                gain[index] = min(gain[index], gain[index + 1] + attackStep)
            }
            for index in 1..<frames {
                gain[index] = min(gain[index], gain[index - 1] + releaseStep)
            }
        }
        return gain
    }
}
