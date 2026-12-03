import Analysis
import Audio
import Foundation

/// Synthesized test signals. Tests never read recorded music.
enum Signals {
    /// A sine at `frequency` Hz whose peak is `level` dBFS, the same on every
    /// channel (EBU Tech 3341's test signals are specified this way).
    static func sine(
        frequency: Double, levelDBFS: Double, seconds: Double, channels: Int = 2,
        sampleRate: Double = 48_000
    ) -> AudioBuffer {
        let amplitude = Float(pow(10, levelDBFS / 20))
        let count = Int(seconds * sampleRate)
        let wave = (0..<count).map { index in
            amplitude * Float(sin(2 * .pi * frequency * Double(index) / sampleRate))
        }
        return AudioBuffer(
            channels: Array(repeating: wave, count: channels), sampleRate: sampleRate)
    }

    /// Silence.
    static func silence(seconds: Double, sampleRate: Double = 48_000) -> AudioBuffer {
        let count = Int(seconds * sampleRate)
        return AudioBuffer(channels: [[Float](repeating: 0, count: count)], sampleRate: sampleRate)
    }

    /// `first` followed by `second` (same rate and channel count).
    static func concatenate(_ first: AudioBuffer, _ second: AudioBuffer) -> AudioBuffer {
        AudioBuffer(
            channels: zip(first.channels, second.channels).map { $0 + $1 },
            sampleRate: first.sampleRate)
    }
}
