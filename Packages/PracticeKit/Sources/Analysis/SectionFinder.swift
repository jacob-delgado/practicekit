import Accelerate
import Audio
import Foundation

/// A part of a song the finder thinks it heard, with a guessed name.
public struct SectionSuggestion: Equatable, Sendable {
    /// The guessed name ("Chorus"); shown with a "?" until confirmed.
    public let name: String
    /// Where it starts, in seconds.
    public let start: Double
    /// Where it ends, in seconds.
    public let end: Double

    /// The part called `name`, from `start` to `end` seconds.
    public init(name: String, start: Double, end: Double) {
        self.name = name
        self.start = start
        self.end = end
    }
}

/// Suggests a song's sections from its repeated parts (self-similarity, as
/// in Foote 2000). Each second gets two descriptions: the chord colors
/// (chroma) of the harmony, and how loud each instrument is against its own
/// average, since a rock chorus in the same key as its verse is told apart
/// mostly by the band getting louder and busier. A checkerboard kernel along
/// the self-similarity matrix finds where the music changes, and parts that
/// sound alike are grouped and named. The names are guesses for the person
/// to confirm.
public enum SectionFinder {
    /// The kernel's half width, in seconds: changes closer together than this
    /// are not told apart.
    static let kernelSeconds = 6
    /// The shortest section suggested, in seconds.
    static let shortestSeconds = 8
    /// How alike two parts must sound, 0 to 1, to count as the same part.
    static let sameness: Float = 0.85

    /// The suggested sections of a song from its stems: `harmony` are the
    /// stems that carry the chords (the bass and the guitar), mixed here;
    /// `layers` are the instruments whose loudness marks the parts. None for
    /// a song too short to have sections.
    public static func suggest(
        harmony: [AudioSamples], layers: [AudioSamples]
    ) -> [SectionSuggestion] {
        guard let first = harmony.first else { return [] }
        let mixed = harmony.dropFirst().reduce(first.mono) { sum, stem in
            let mono = stem.mono
            return zip(sum, mono).map { $0 + $1 }
        }
        let chords = AudioSamples(channels: [mixed], sampleRate: first.sampleRate)
        let chroma = chromaPerSecond(chords)
        let seconds = chroma.count
        guard seconds >= 2 * shortestSeconds else { return [] }
        let energy = loudnessPerSecond(layers, seconds: seconds)
        let similarity = selfSimilarity(chroma: chroma, energy: energy)
        let boundaries = [0] + peaks(in: novelty(similarity)) + [seconds]
        let segments = zip(boundaries, boundaries.dropFirst()).map { $0..<$1 }
        let labels = cluster(segments, similarity: similarity)
        let names = name(labels)
        let length = Double(chords.frameCount) / chords.sampleRate
        return segments.enumerated().map { index, range in
            SectionSuggestion(
                name: names[index], start: Double(range.lowerBound),
                end: index == segments.count - 1 ? length : Double(range.upperBound))
        }
    }

    /// The suggested sections of a whole mix, without stems.
    public static func suggest(for audio: AudioSamples) -> [SectionSuggestion] {
        suggest(harmony: [audio], layers: [audio])
    }

    // MARK: - Features

    /// One normalized 12-bin chroma vector per second.
    static func chromaPerSecond(_ audio: AudioSamples) -> [[Float]] {
        let hop = Int(audio.sampleRate / 2)
        guard
            let spectrogram = Spectrogram(
                mono: audio.mono, sampleRate: audio.sampleRate, fftSize: 8_192, hop: hop)
        else { return [] }
        let low = max(1, spectrogram.bin(ofFrequency: 65))
        let high = min(spectrogram.fftSize / 2 - 1, spectrogram.bin(ofFrequency: 2_100))
        let pitchClass = (0..<spectrogram.fftSize / 2).map { bin -> Int in
            let frequency = max(spectrogram.frequency(ofBin: Double(bin)), 1)
            let semitones = Int((12 * log2(frequency / 440)).rounded())
            return ((semitones + 9) % 12 + 12) % 12
        }
        let halves = spectrogram.frames.map { frame -> [Float] in
            var chroma = [Float](repeating: 0, count: 12)
            for bin in low...high { chroma[pitchClass[bin]] += frame[bin] }
            return chroma
        }
        return stride(from: 0, to: halves.count - 1, by: 2).map {
            normalized(vDSP.add(halves[$0], halves[$0 + 1]))
        }
    }

    /// Each layer's loudness per second in decibels, as standard scores
    /// against that layer's own average, so a quiet stem counts as much as a
    /// loud one.
    static func loudnessPerSecond(_ layers: [AudioSamples], seconds: Int) -> [[Float]] {
        let columns = layers.map { layer -> [Float] in
            let mono = layer.mono
            let size = Int(layer.sampleRate)
            let decibels = (0..<seconds).map { second -> Float in
                let start = min(second * size, mono.count)
                let end = min(start + size, mono.count)
                guard end > start else { return -90 }
                let rms = vDSP.rootMeanSquare(mono[start..<end])
                return 20 * log10(max(rms, 1e-5))
            }
            let mean = vDSP.mean(decibels)
            let spread = max(standardDeviation(decibels), 1)
            return decibels.map { ($0 - mean) / spread }
        }
        return (0..<seconds).map { second in columns.map { $0[second] } }
    }

    private static func normalized(_ vector: [Float]) -> [Float] {
        let length = sqrt(vDSP.sumOfSquares(vector))
        return length > 1e-6 ? vDSP.divide(vector, length) : vector
    }

    // MARK: - Structure

    /// How alike each pair of seconds sounds, 0 to 1: half the chords, half
    /// the loudness of the instruments.
    static func selfSimilarity(chroma: [[Float]], energy: [[Float]]) -> [[Float]] {
        let layers = Float(max(energy.first?.count ?? 1, 1))
        return chroma.indices.map { i in
            chroma.indices.map { j in
                let chords = vDSP.dot(chroma[i], chroma[j])
                let loudness = exp(-vDSP.distanceSquared(energy[i], energy[j]) / layers)
                return 0.5 * chords + 0.5 * loudness
            }
        }
    }

    /// How much the music changes at each second: a Gaussian-tapered
    /// checkerboard kernel slid along the diagonal.
    static func novelty(_ similarity: [[Float]]) -> [Float] {
        let count = similarity.count
        let half = kernelSeconds
        return (0..<count).map { center -> Float in
            // Near the ends the kernel's cross terms fall outside the song and
            // everything left looks like change; only a full kernel counts.
            guard center >= half, center <= count - half else { return 0 }
            var sum: Float = 0
            for row in -half..<half {
                for column in -half..<half {
                    let i = center + row
                    let j = center + column
                    guard i >= 0, j >= 0, i < count, j < count else { continue }
                    let sign: Float = (row < 0) == (column < 0) ? 1 : -1
                    let distance = Float(row * row + column * column) / Float(half * half)
                    sum += sign * exp(-distance) * similarity[i][j]
                }
            }
            return sum
        }
    }

    /// The seconds where the novelty peaks clearly, at least
    /// ``shortestSeconds`` apart and away from the ends.
    static func peaks(in novelty: [Float]) -> [Int] {
        let threshold = vDSP.mean(novelty) + 0.5 * standardDeviation(novelty)
        var found: [Int] = []
        guard novelty.count >= 2 * shortestSeconds else { return [] }
        for second in shortestSeconds...(novelty.count - shortestSeconds) {
            let window =
                max(0, second - shortestSeconds)...min(novelty.count - 1, second + shortestSeconds)
            guard novelty[second] > threshold, novelty[second] == novelty[window].max() else {
                continue
            }
            if let last = found.last, second - last < shortestSeconds { continue }
            found.append(second)
        }
        return found
    }

    private static func standardDeviation(_ values: [Float]) -> Float {
        let mean = vDSP.mean(values)
        return sqrt(vDSP.mean(vDSP.square(vDSP.add(-mean, values))))
    }

    // MARK: - Names

    /// A label per segment; segments that sound alike share one. Two
    /// segments' likeness is the average similarity of their seconds, and a
    /// segment joins the first earlier group it is alike enough to.
    static func cluster(_ segments: [Range<Int>], similarity: [[Float]]) -> [Int] {
        var groups: [[Int]] = []
        var labels: [Int] = []
        for (index, segment) in segments.enumerated() {
            let match = groups.firstIndex { group in
                let likeness = group.map { likenessOf(segments[$0], segment, similarity) }
                return vDSP.mean(likeness) >= sameness
            }
            if let match {
                groups[match].append(index)
                labels.append(match)
            } else {
                groups.append([index])
                labels.append(groups.count - 1)
            }
        }
        return labels
    }

    private static func likenessOf(
        _ first: Range<Int>, _ second: Range<Int>, _ similarity: [[Float]]
    ) -> Float {
        var sum: Float = 0
        for i in first { for j in second { sum += similarity[i][j] } }
        return sum / Float(first.count * second.count)
    }

    /// Guessed names: the most repeated part is the chorus (on a tie, the one
    /// that first comes later), another repeated part the verse, and a part
    /// heard once is the intro at the start, the outro at the end, and a
    /// bridge between (or numbered parts, when there are several).
    public static func name(_ labels: [Int]) -> [String] {
        let counts = Dictionary(labels.map { ($0, 1) }, uniquingKeysWith: +)
        let firstSeen = Dictionary(labels.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        let repeated = counts.filter { $0.value > 1 }.keys.sorted {
            counts[$0] != counts[$1]
                ? counts[$0] ?? 0 > counts[$1] ?? 0 : firstSeen[$0] ?? 0 > firstSeen[$1] ?? 0
        }
        var names: [Int: String] = [:]
        for (rank, label) in repeated.enumerated() {
            names[label] =
                ["Chorus", "Verse"].indices.contains(rank)
                ? ["Chorus", "Verse"][rank] : "Part \(rank + 1)"
        }
        let lone = labels.indices.filter {
            names[labels[$0]] == nil && $0 != 0 && $0 != labels.count - 1
        }
        return labels.enumerated().map { index, label in
            if let name = names[label] { return name }
            if index == 0 { return "Intro" }
            if index == labels.count - 1 { return "Outro" }
            // One part heard once mid-song is the bridge; several are only
            // numbered, since nothing says which one is.
            return lone.count == 1 ? "Bridge" : "Part \((lone.firstIndex(of: index) ?? 0) + 1)"
        }
    }
}

extension SectionFinder {
    /// `suggestions`, found on whole seconds, with each edge between the
    /// first and last of `beats` moved to the nearest downbeat: the beats
    /// in bars of `beatsPerBar`, each bar starting on the beat of its
    /// group struck hardest on average by `strengths`, as a band hits the
    /// one. The song's ends stay, as does an edge outside the beats, as
    /// before the drums come in, and a part whose edges would meet. With
    /// no beats, as where none were found, they're as found.
    public static func snapped(
        _ suggestions: [SectionSuggestion], toBarsOf beats: [Double], strengths: [Double],
        beatsPerBar: Int
    ) -> [SectionSuggestion] {
        let downbeats = downbeats(of: beats, strengths: strengths, beatsPerBar: beatsPerBar)
        guard let firstBeat = beats.first, let lastBeat = beats.last, !downbeats.isEmpty else {
            return suggestions
        }
        func snap(_ edge: Double) -> Double {
            guard edge > firstBeat, edge < lastBeat else { return edge }
            return downbeats.min { abs($0 - edge) < abs($1 - edge) } ?? edge
        }
        return suggestions.indices.map { index in
            let found = suggestions[index]
            let start = index == suggestions.startIndex ? found.start : snap(found.start)
            let end = index == suggestions.endIndex - 1 ? found.end : snap(found.end)
            guard end > start else { return found }
            return SectionSuggestion(name: found.name, start: start, end: end)
        }
    }

    /// The beats of `beats` that start a bar of `beatsPerBar`: every
    /// so many from the first of a bar's beats struck hardest on average
    /// by `strengths`, the earliest on a tie. None without a bar's beats.
    private static func downbeats(
        of beats: [Double], strengths: [Double], beatsPerBar: Int
    ) -> [Double] {
        guard beatsPerBar > 0, beats.count >= beatsPerBar, strengths.count == beats.count else {
            return []
        }
        let means = (0..<beatsPerBar).map { first in
            let run = stride(from: first, to: strengths.count, by: beatsPerBar).map {
                strengths[$0]
            }
            return run.reduce(0, +) / Double(run.count)
        }
        let first = means.indices.max { means[$0] < means[$1] } ?? 0
        return stride(from: first, to: beats.count, by: beatsPerBar).map { beats[$0] }
    }
}
