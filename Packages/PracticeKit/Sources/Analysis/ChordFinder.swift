import Accelerate
import Audio
import Foundation

/// A chord heard from one time to another: a first draft for the person to
/// correct.
public struct ChordGuess: Equatable, Sendable {
    /// The kinds of chord guessed: rock and pop are mostly these.
    public enum Quality: Equatable, Sendable, CaseIterable {
        case major, minor, dominant7
    }

    /// The root: 0 is C, 1 C♯, up to 11, B.
    public let root: Int
    /// Major, minor or dominant seventh.
    public let quality: Quality
    /// When it starts, in seconds.
    public let start: Double
    /// When it ends.
    public let end: Double

    /// A `quality` chord on `root` from `start` to `end`.
    public init(root: Int, quality: Quality, start: Double, end: Double) {
        self.root = root
        self.quality = quality
        self.start = start
        self.end = end
    }
}

/// Guesses a song's chords from its harmony (the guitar and keys) and its
/// bass: the harmony's pitch classes (chroma) on each beat are matched
/// against major, minor and seventh chords, the bass's strongest note
/// favoring a root, the song's key favoring its own chords, and a change
/// costing a little, so the chords don't flicker from beat to beat.
public enum ChordFinder {
    private static let fftSize = 8192
    private static let hop = 2048
    /// What a change of chord costs against how well a chord fits a beat.
    private static let changeCost: Float = 0.12

    /// The chords in `harmony`, beat by beat (`beats`, in seconds; every
    /// half second when there are none). `tuningOffset` is how far the
    /// recording sits from A440, in semitones.
    public static func find(
        harmony: AudioSamples, bass: AudioSamples? = nil, beats: [Double] = [],
        key: KeyEstimate? = nil, tuningOffset: Double = 0
    ) -> [ChordGuess] {
        let duration = Double(harmony.frameCount) / harmony.sampleRate
        guard let frames = chroma(harmony, low: 80, high: 2_100, tuningOffset: tuningOffset)
        else { return [] }
        let bassNotes = bass.map { NoteRoll.analyze($0, voices: 1, tuningOffset: tuningOffset) }
        let edges = segments(beats: beats, duration: duration)
        let frameSeconds = Double(hop) / harmony.sampleRate
        let center = Double(fftSize) / 2 / harmony.sampleRate
        func average(_ frames: [[Float]], _ start: Double, _ end: Double) -> [Float] {
            let first = max(0, Int(((start - center) / frameSeconds).rounded(.up)))
            let last = min(frames.count - 1, Int(((end - center) / frameSeconds).rounded(.down)))
            guard first <= last else {
                let nearest = min(
                    max(Int(((start - center) / frameSeconds).rounded()), 0), frames.count - 1)
                return frames[nearest]
            }
            return frames[first...last].dropFirst().reduce(frames[first]) { vDSP.add($0, $1) }
        }
        let harmonyPerBeat = edges.map { average(frames, $0.start, $0.end) }
        let bassPerBeat = edges.map { edge in bassNotes.flatMap { root(of: $0, edge) } }
        let loudest = harmonyPerBeat.map(vDSP.sum).max() ?? 0
        guard loudest > 1e-6 else { return [] }
        let scores = zip(harmonyPerBeat, bassPerBeat).map { chroma, bass in
            fit(chroma, bass: bass, key: key, isQuiet: vDSP.sum(chroma) < loudest * 0.03)
        }
        let path = smoothest(scores)
        return merge(path, edges)
    }

    // MARK: - Chroma

    /// Each frame's energy per pitch class between `low` and `high` Hz.
    private static func chroma(
        _ audio: AudioSamples, low: Double, high: Double, tuningOffset: Double
    ) -> [[Float]]? {
        guard
            let spectrogram = Spectrogram(
                mono: audio.mono, sampleRate: audio.sampleRate, fftSize: fftSize, hop: hop)
        else { return nil }
        let first = max(1, spectrogram.bin(ofFrequency: low))
        let last = min(fftSize / 2 - 1, spectrogram.bin(ofFrequency: high))
        guard first < last else { return nil }
        let pitchClass = (first...last).map { bin -> Int in
            let frequency = spectrogram.frequency(ofBin: Double(bin))
            let semitones = Int((12 * log2(frequency / 440) - tuningOffset).rounded())
            return ((semitones + 9) % 12 + 12) % 12
        }
        return spectrogram.frames.map { frame in
            peakChroma(frame, bins: first...last, pitchClass: pitchClass)
        }
    }

    /// A frame's pitch classes from its spectral peaks only: a bin counts
    /// when it is a local maximum standing at least twice its
    /// neighborhood's average, by how far it stands above it. Distortion
    /// and drum bleed raise every bin; only notes make peaks.
    private static func peakChroma(
        _ frame: [Float], bins: ClosedRange<Int>, pitchClass: [Int]
    ) -> [Float] {
        let reach = 15
        var running = [Float](repeating: 0, count: frame.count + 1)
        for (index, value) in frame.enumerated() { running[index + 1] = running[index] + value }
        var chroma = [Float](repeating: 0, count: 12)
        for (index, bin) in bins.enumerated() where bin > 0 && bin < frame.count - 1 {
            let value = frame[bin]
            guard value > frame[bin - 1], value >= frame[bin + 1] else { continue }
            let low = max(0, bin - reach)
            let high = min(frame.count, bin + reach + 1)
            let average = (running[high] - running[low]) / Float(high - low)
            if value > average * 2 { chroma[pitchClass[index]] += value - average }
        }
        return chroma
    }

    /// The bass's pitch class over most of a beat, if it plays one.
    private static func root(of bass: NoteRoll, _ edge: (start: Double, end: Double)) -> Int? {
        var held: [Int: Double] = [:]
        for note in bass.notes where note.end > edge.start && note.start < edge.end {
            held[note.midi % 12, default: 0] +=
                min(note.end, edge.end) - max(note.start, edge.start)
        }
        guard let longest = held.max(by: { $0.value < $1.value }),
            longest.value >= (edge.end - edge.start) / 3
        else { return nil }
        return longest.key
    }

    // MARK: - Fitting

    /// The states a beat can be in: each chord, then none.
    private static let chords: [(root: Int, quality: ChordGuess.Quality)] =
        (0..<12).flatMap { root in ChordGuess.Quality.allCases.map { (root, $0) } }
    private static var none: Int { chords.count }

    private static func template(_ root: Int, _ quality: ChordGuess.Quality) -> [Float] {
        var weights = [Float](repeating: 0, count: 12)
        let tones: [(Int, Float)] =
            switch quality {
            case .major: [(0, 1), (4, 1), (7, 1)]
            case .minor: [(0, 1), (3, 1), (7, 1)]
            case .dominant7: [(0, 1), (4, 1), (7, 1), (10, 0.8)]
            }
        for (interval, weight) in tones { weights[(root + interval) % 12] = weight }
        let length = vDSP.sumOfSquares(weights).squareRoot()
        return vDSP.divide(weights, length)
    }

    private static let templates = chords.map { template($0.root, $0.quality) }

    /// How well each state fits one beat, 0 to about 1.
    private static func fit(
        _ chroma: [Float], bass bassRoot: Int?, key: KeyEstimate?, isQuiet: Bool
    ) -> [Float] {
        if isQuiet { return [Float](repeating: 0, count: chords.count) + [1] }
        let length = vDSP.sumOfSquares(chroma).squareRoot()
        let shape = length > 0 ? vDSP.divide(chroma, length) : chroma
        var scores = chords.indices.map { index -> Float in
            let (root, quality) = chords[index]
            var score = vDSP.dot(shape, templates[index])
            // A seventh must earn its extra note.
            if quality == .dominant7 { score -= 0.04 }
            if bassRoot == root { score += 0.1 }
            if let key, isInKey(root, quality, key) { score += 0.04 }
            return score
        }
        scores.append(0.35)
        return scores
    }

    /// Whether the chord is one of the key's own: I, ii, iii, IV, V(7), vi
    /// of the major key (a minor key's relative major).
    private static func isInKey(
        _ root: Int, _ quality: ChordGuess.Quality, _ key: KeyEstimate
    )
        -> Bool
    {
        let tonic = key.isMinor ? (key.tonic + 3) % 12 : key.tonic
        let degree = ((root - tonic) % 12 + 12) % 12
        switch quality {
        case .major: return [0, 5, 7].contains(degree)
        case .minor: return [2, 4, 9].contains(degree)
        case .dominant7: return degree == 7
        }
    }

    // MARK: - Smoothing

    /// The states that fit best overall, a change costing ``changeCost``
    /// (Viterbi).
    private static func smoothest(_ scores: [[Float]]) -> [Int] {
        guard let first = scores.first else { return [] }
        var total = first
        var from: [[Int]] = []
        for beat in scores.dropFirst() {
            let best = total.indices.max { total[$0] < total[$1] } ?? 0
            var next = [Float](repeating: 0, count: beat.count)
            var back = [Int](repeating: 0, count: beat.count)
            for state in beat.indices {
                let stay = total[state]
                let move = total[best] - changeCost
                if stay >= move {
                    next[state] = stay + beat[state]
                    back[state] = state
                } else {
                    next[state] = move + beat[state]
                    back[state] = best
                }
            }
            total = next
            from.append(back)
        }
        var state = total.indices.max { total[$0] < total[$1] } ?? 0
        var path = [state]
        for back in from.reversed() {
            state = back[state]
            path.append(state)
        }
        return path.reversed()
    }

    /// Runs of the same chord, as guesses; beats with none are left out.
    private static func merge(
        _ path: [Int], _ edges: [(start: Double, end: Double)]
    )
        -> [ChordGuess]
    {
        var guesses: [ChordGuess] = []
        var index = 0
        while index < path.count {
            var end = index
            while end + 1 < path.count, path[end + 1] == path[index] { end += 1 }
            if path[index] != none {
                let (root, quality) = chords[path[index]]
                guesses.append(
                    ChordGuess(
                        root: root, quality: quality, start: edges[index].start,
                        end: edges[end].end))
            }
            index = end + 1
        }
        return guesses
    }

    /// The beats as spans, from the song's start to its end.
    private static func segments(
        beats: [Double], duration: Double
    ) -> [(start: Double, end: Double)] {
        var marks = beats.filter { $0 > 0 && $0 < duration }
        if marks.count < 2 {
            marks = Array(stride(from: 0.5, to: duration, by: 0.5))
        }
        let edges = [0] + marks + [duration]
        return zip(edges, edges.dropFirst()).filter { $1 - $0 > 0.05 }.map { ($0, $1) }
    }
}
