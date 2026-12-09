import Foundation

/// The click waveforms, synthesized once (never recorded audio) before
/// playing starts, so the audio thread only reads them.
public final class ClickSounds: Sendable {
    /// The four strengths of one sound.
    struct Voices: Sendable {
        let strongAccent: [Float]
        let accent: [Float]
        let normal: [Float]
        let subdivision: [Float]
    }

    /// How a click is struck: its pitch, against an ordinary beat's, and
    /// its level. The strong accent is told from an accent by pitch alone,
    /// an accent being at full level.
    private enum Strength {
        case strongAccent, accent, normal, subdivision

        var pitch: Double {
            switch self {
            case .strongAccent: 2
            case .accent: 1.5
            case .normal, .subdivision: 1
            }
        }

        var level: Float {
            switch self {
            case .strongAccent, .accent: 1
            case .normal: 0.7
            case .subdivision: 0.35
            }
        }
    }

    private let voices: [ClickSound: Voices]

    /// Every sound at `sampleRate`.
    public init(sampleRate: Double) {
        var voices: [ClickSound: Voices] = [:]
        for sound in ClickSound.allCases {
            voices[sound] = Voices(
                strongAccent: Self.make(sound, .strongAccent, rate: sampleRate),
                accent: Self.make(sound, .accent, rate: sampleRate),
                normal: Self.make(sound, .normal, rate: sampleRate),
                subdivision: Self.make(sound, .subdivision, rate: sampleRate))
        }
        self.voices = voices
    }

    func voices(for sound: ClickSound) -> Voices? { voices[sound] }

    /// The samples of one click of `sound`, accented or not, for other
    /// players (the song's own beat-locked click).
    public func samples(of sound: ClickSound, accented: Bool) -> [Float] {
        guard let voices = voices[sound] else { return [] }
        return accented ? voices.accent : voices.normal
    }

    private static func make(_ sound: ClickSound, _ strength: Strength, rate: Double) -> [Float] {
        let seconds = sound == .hiHat ? 0.05 : 0.03
        let count = Int(seconds * rate)
        let pitch = strength.pitch
        let hiss = sound == .hiHat ? Self.hiss(count: count, strength: strength) : []
        return (0..<count).map { index in
            let time = Double(index) / rate
            let envelope = Float(exp(-time / (seconds / 5)))
            let sample: Double =
                switch sound {
                // Cosines, so each click starts at full level on its beat.
                case .click, .spoken: cos(2 * .pi * 1_500 * pitch * time)
                case .woodblock:
                    cos(2 * .pi * 900 * pitch * time) * 0.7 + cos(2 * .pi * 2_250 * pitch * time)
                        * 0.3
                case .hiHat: hiss[index]
                }
            return Float(sample) * envelope * strength.level
        }
    }

    /// `count` samples of a hi-hat's hiss, which has no pitch to raise:
    /// white noise, softer for an ordinary beat, and for the strong accent
    /// each sample less the one before, which keeps the highs and drops the
    /// lows, so it rings brighter as loud.
    private static func hiss(count: Int, strength: Strength) -> [Double] {
        var noise = Noise()
        let white = (0...count).map { _ in Double.random(in: -1...1, using: &noise) }
        switch strength {
        case .strongAccent:
            // Scaled to white noise's loudness, its rare peaks past full
            // scale held there.
            return zip(white.dropFirst(), white).map { min(max(($0 - $1) * 0.7, -1), 1) }
        case .accent: return Array(white.dropFirst())
        case .normal, .subdivision: return white.dropFirst().map { $0 * 0.8 }
        }
    }
}

/// The hi-hat's noise (SplitMix64), the same run each time from a fixed
/// seed, so the hi-hat sounds alike on every launch and a test hears what
/// the person does.
private struct Noise: RandomNumberGenerator {
    private var state: UInt64 = 0x5eed

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xbf58_476d_1ce4_e5b9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94d0_49bb_1331_11eb
        return mixed ^ (mixed >> 31)
    }
}

/// The words of the spoken count, rendered once (by speech synthesis, never
/// recorded audio) before the audio thread reads them: "one" to "eight",
/// then "and".
public final class SpokenWords: Sendable {
    /// The beats' words, "one" first, then "and" last.
    let words: [[Float]]

    /// Words for beats one to eight and "and", as samples at the metronome's
    /// rate; nil unless all nine are there and none is empty.
    public init?(_ words: [[Float]]) {
        guard words.count == 9, !words.contains(where: \.isEmpty) else { return nil }
        self.words = words
    }

    /// The word for `beat` (from 0), or "and" for a subdivision.
    func word(forBeat beat: Int?) -> [Float] {
        guard let beat else { return words[8] }
        return words[min(beat, 7)]
    }

    /// `samples` with the quiet before the first sound and after the last
    /// cut off, so each word starts on its beat.
    public static func trimmed(_ samples: [Float], threshold: Float = 0.02) -> [Float] {
        guard let first = samples.firstIndex(where: { abs($0) > threshold }),
            let last = samples.lastIndex(where: { abs($0) > threshold })
        else { return [] }
        return Array(samples[first...last])
    }
}
