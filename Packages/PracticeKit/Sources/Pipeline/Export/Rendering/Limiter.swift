import Accelerate
import Analysis
import Audio
import Foundation

/// A true-peak limiter for exported mixes: the waveform a player or an
/// encoder rebuilds never rises above the ceiling, between samples as
/// well as at them (``TruePeak``). Gain ramps down over a few
/// milliseconds before a peak, so it is already low when the peak
/// arrives, and recovers slowly after, so the limiting is not heard as a
/// click or pumping.
public enum Limiter {
    /// How long the gain takes to come down before a peak.
    static let attackSeconds = 0.005
    /// How long it takes to recover fully after one.
    static let releaseSeconds = 0.05
    /// Passes that bring each peak down on its own. A point between
    /// samples is rebuilt from a dozen frames around it, whose gains
    /// differ where they ramp, so a pass can leave it a hundredth of a
    /// decibel or two over; the next measures again, and lowers only what
    /// is still over.
    private static let shapedPasses = 4
    /// How far under the ceiling the first pass aims, so music is limited
    /// in one pass: each pass takes as long as measuring the whole mix.
    /// Later passes aim at the ceiling itself.
    private static let firstPassHeadroom = Decibels(-0.03)
    /// Passes after those, each lowering the whole mix by what its loudest
    /// peak is still over: never needed for music, but certain to end,
    /// as scaling every frame alike scales every peak alike.
    private static let evenPasses = 4

    /// `audio` with every peak above `ceiling` brought down to it, and the
    /// rest as it was.
    public static func limit(_ audio: AudioSamples, ceiling: TruePeak) -> AudioSamples {
        // One float step down, so rounding cannot land a peak above.
        let limit = Float(pow(10, ceiling.value / 20)).nextDown
        let firstAim = limit * Float(pow(10, firstPassHeadroom.value / 20))
        var limited = audio
        for pass in 0..<(shapedPasses + evenPasses) {
            let peaks = TruePeak.framePeaks(of: limited)
            guard let loudest = peaks.max(), loudest > limit else { break }
            let gain =
                pass < shapedPasses
                ? gainCurve(
                    for: peaks, limit: pass == 0 ? firstAim : limit, sampleRate: audio.sampleRate)
                : [Float](repeating: (limit / loudest).nextDown, count: peaks.count)
            limited = AudioSamples(
                channels: limited.channels.map { vDSP.multiply($0, gain) },
                sampleRate: limited.sampleRate)
        }
        return limited
    }

    /// The gain for each frame that brings each of `peaks` down to `limit`,
    /// coming down before it and recovering after.
    private static func gainCurve(for peaks: [Float], limit: Float, sampleRate: Double) -> [Float] {
        let frames = peaks.count
        var gain = peaks.map { peak in peak > limit ? (limit / peak).nextDown : 1 }
        // Each pass only ever lowers the gain, so it stays at or below what
        // every peak needs.
        let attackStep = Float(1 / max(1, attackSeconds * sampleRate))
        let releaseStep = Float(1 / max(1, releaseSeconds * sampleRate))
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
