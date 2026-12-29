import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// Synthesized stems and drums a suite of the renderer's tests mixes,
/// and how it reads what the render did to them.
protocol MixRenderFixtures {}

extension MixRenderFixtures {
    static var rate: Double { 44_100 }

    static func tone(_ frequency: Double, amplitude: Float, seconds: Double = 2) -> [Float] {
        (0..<Int(rate * seconds)).map { index -> Float in
            let phase: Double = 2 * .pi * frequency * Double(index) / rate
            return amplitude * Float(sin(phase))
        }
    }

    /// Each stem a different pitch, so a mix can be checked for which it holds.
    static func stems(amplitude: Float = 0.1) -> [Stem: AudioSamples] {
        let pitches: [Stem: Double] = [.drums: 110, .bass: 220, .other: 440, .vocals: 880]
        return pitches.mapValues {
            let wave = tone($0, amplitude: amplitude)
            return AudioSamples(channels: [wave, wave], sampleRate: rate)
        }
    }

    static func variant(_ name: String, speed: Double = 1) throws -> ExportVariant {
        try #require(
            ExportVariant.all(transpose: Semitones(0), speeds: [speed]).first {
                $0.recipe.name == name && $0.speed == speed
            })
    }

    static func peak(_ samples: [Float]) -> Float { samples.map(abs).max() ?? 0 }

    /// Drums: a quiet low tone, and a 2 ms hit `hit` loud every half
    /// second from half a second in, for 3 s. The hits stand far over the
    /// drums' loudness, as a lightly compressed kit's do.
    static func drums(hit: Float) -> AudioSamples {
        let halfSecond = Int(rate / 2)
        let wave = tone(110, amplitude: 0.1, seconds: 3).enumerated().map { index, sample in
            let sinceHit = index % halfSecond
            guard index >= halfSecond, sinceHit < Int(rate / 500) else { return sample }
            return sample + hit * Float(sin(2 * .pi * 1_000 * Double(sinceHit) / rate))
        }
        return AudioSamples(channels: [wave, wave], sampleRate: rate)
    }

    /// The gain, in decibels, `mix` gave `drums` (``drums(hit:)``), read
    /// off the tone before the first hit, which the limiter's look-ahead
    /// doesn't reach.
    static func matchingGain(of drums: AudioSamples, in mix: AudioSamples) -> Double {
        let beforeHits = Int(rate * 0.4)
        let before = peak(Array(drums.channels[0][..<beforeHits]))
        return 20 * log10(Double(peak(Array(mix.channels[0][..<beforeHits])) / before))
    }

    /// `audio` `decibels` louder.
    static func gained(_ audio: AudioSamples, by decibels: Double) -> AudioSamples {
        let factor = Float(pow(10, decibels / 20))
        return AudioSamples(
            channels: audio.channels.map { $0.map { $0 * factor } }, sampleRate: audio.sampleRate)
    }
}
