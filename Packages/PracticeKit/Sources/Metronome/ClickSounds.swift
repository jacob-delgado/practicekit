import Foundation

/// The click waveforms, synthesized once (never recorded audio) before
/// playing starts, so the audio thread only reads them.
public final class ClickSounds: Sendable {
    /// The three strengths of one sound.
    struct Voices: Sendable {
        let accent: [Float]
        let normal: [Float]
        let subdivision: [Float]
    }

    private let voices: [ClickSound: Voices]

    /// Every sound at `sampleRate`.
    public init(sampleRate: Double) {
        var voices: [ClickSound: Voices] = [:]
        for sound in ClickSound.allCases {
            voices[sound] = Voices(
                accent: Self.make(sound, pitch: 1.5, level: 1, rate: sampleRate),
                normal: Self.make(sound, pitch: 1, level: 0.7, rate: sampleRate),
                subdivision: Self.make(sound, pitch: 1, level: 0.35, rate: sampleRate))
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

    private static func make(
        _ sound: ClickSound, pitch: Double, level: Float, rate: Double
    ) -> [Float] {
        let seconds = sound == .hiHat ? 0.05 : 0.03
        let count = Int(seconds * rate)
        var noise = SystemRandomNumberGenerator()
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
                case .hiHat: Double.random(in: -1...1, using: &noise) * (pitch > 1 ? 1 : 0.8)
                }
            return Float(sample) * envelope * level
        }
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
