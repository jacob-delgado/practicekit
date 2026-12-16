import Analysis
import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary

/// The waveform's zoom and stem lanes.
extension PlayerModel {
    /// Peaks kept for each stem: enough for 16x zoom across a wide window.
    nonisolated static let peakBuckets = 12_800

    /// The furthest the waveform zooms in.
    static let maximumZoom = 16.0

    /// The seconds shown at the current zoom, following the play position
    /// `position` (a quarter of the way in, so what's coming shows); nil for
    /// the whole song.
    func window(around position: Double) -> ClosedRange<Double>? {
        guard zoom > 1, durationSeconds > 0 else { return nil }
        let width = durationSeconds / zoom
        let start = min(max(0, position - width / 4), durationSeconds - width)
        return start...(start + width)
    }

    /// The song as heard: each stem's shape at its level under mute and
    /// solo, added up, so the waveform follows the mixer.
    var mixedPeaks: [Float] {
        let count = stemPeaks.values.map(\.count).max() ?? 0
        guard count > 0 else { return peaks }
        var mixed = [Float](repeating: 0, count: count)
        for stem in Stem.allCases {
            guard let values = stemPeaks[stem] else { continue }
            let gain = mix.effectiveGain(of: stem)
            guard gain > 0 else { continue }
            for index in values.indices where index < count { mixed[index] += values[index] * gain }
        }
        let loudest = mixed.max() ?? 0
        return loudest > 0 ? mixed.map { $0 / loudest } : mixed
    }

    /// Whether `stem` is heard under the mixer's mute and solo.
    func isHeard(_ stem: Stem) -> Bool { mix.effectiveGain(of: stem) > 0 }

    func zoomIn() { zoom = min(zoom * 2, Self.maximumZoom) }
    func zoomOut() { zoom = max(zoom / 2, 1) }
    func zoomToFit() { zoom = 1 }
}

/// Reading the stems: their sound for the player, and the shapes the
/// waveform draws.
extension PlayerModel {
    struct Decoded: Sendable {
        let stems: [Stem: AudioSamples]
        let peaks: [Float]
        let stemPeaks: [Stem: [Float]]
        let durationSeconds: Double
    }

    nonisolated static func decode(_ files: StemFiles) throws -> Decoded {
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases { stems[stem] = try AudioFile.load(files.url(for: stem)) }
        var stemPeaks: [Stem: [Float]] = [:]
        for (stem, samples) in stems {
            stemPeaks[stem] = WaveformPeaks(of: samples, buckets: peakBuckets).values
        }
        // The whole song's shape from the stems' finer peaks: reading every
        // sample again would only find the same largest ones.
        let peaks = WaveformPeaks(
            combining: Stem.allCases.compactMap { stemPeaks[$0] }, into: 800)
        let drums = stems[.drums]
        return Decoded(
            stems: stems, peaks: peaks.values, stemPeaks: stemPeaks,
            durationSeconds: Double(drums?.frameCount ?? 0) / (drums?.sampleRate ?? 44_100))
    }
}
