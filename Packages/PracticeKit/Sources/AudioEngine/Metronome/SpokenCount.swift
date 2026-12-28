@preconcurrency import AVFoundation
import Metronome
import Synchronization

/// Renders the spoken count's words ("one" to "eight", "and") with the
/// system's speech synthesizer, offline: nothing is heard while rendering
/// and no recorded audio is used.
@MainActor
public enum SpokenCount {
    static let words = ["one", "two", "three", "four", "five", "six", "seven", "eight", "and"]

    /// The words at `sampleRate`, trimmed to start on the beat; nil if speech
    /// synthesis is not available.
    public static func render(sampleRate: Double) async -> SpokenWords? {
        let synthesizer = AVSpeechSynthesizer()
        let ends = WordEnds()
        synthesizer.delegate = ends
        var rendered: [[Float]] = []
        for word in words {
            guard
                let samples = await speak(
                    word, with: synthesizer, endingBy: ends, sampleRate: sampleRate)
            else { return nil }
            rendered.append(SpokenWords.trimmed(samples))
        }
        // The synthesizer holds its delegate weakly.
        withExtendedLifetime(ends) {}
        return SpokenWords(rendered)
    }

    private static func speak(
        _ word: String, with synthesizer: AVSpeechSynthesizer, endingBy ends: WordEnds,
        sampleRate: Double
    ) async -> [Float]? {
        let utterance = AVSpeechUtterance(string: word)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.55
        let collected = Collected()
        return await withCheckedContinuation { continuation in
            collected.onFinish = { continuation.resume(returning: $0) }
            ends.expect(utterance, collected)
            synthesizer.write(
                utterance, toBufferCallback: Self.collecting(into: collected, at: sampleRate))
            // A synthesizer that never answers must not stall the metronome.
            Task {
                try? await Task.sleep(for: .seconds(5))
                collected.fail()
            }
        }
    }

    /// The synthesizer's buffer callback, made outside the main actor, as
    /// every block the system calls on a thread of its own is: Apple
    /// doesn't say which thread calls it, and one written in a main-actor
    /// method checks on every call that it runs there, which aborts the
    /// app off the main thread (AudioEngine/CLAUDE.md, *Which code runs
    /// where*). It holds only `collected`, which locks, and the rate.
    private nonisolated static func collecting(
        into collected: Collected, at sampleRate: Double
    ) -> AVSpeechSynthesizer.BufferCallback {
        { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            if pcm.frameLength == 0 {
                collected.finish()
            } else {
                collected.append(samples(of: pcm, at: sampleRate))
            }
        }
    }

    /// The buffer's first channel as floats, resampled linearly to `rate`.
    nonisolated static func samples(of buffer: AVAudioPCMBuffer, at rate: Double) -> [Float] {
        let count = Int(buffer.frameLength)
        var source = [Float](repeating: 0, count: count)
        if let floats = buffer.floatChannelData?[0] {
            for index in 0..<count { source[index] = floats[index] }
        } else if let ints = buffer.int16ChannelData?[0] {
            for index in 0..<count { source[index] = Float(ints[index]) / Float(Int16.max) }
        }
        return resample(source, from: buffer.format.sampleRate, to: rate)
    }

    /// `samples` at `from` Hz resampled linearly to `to` Hz.
    nonisolated static func resample(_ samples: [Float], from: Double, to: Double) -> [Float] {
        guard from > 0, to > 0, !samples.isEmpty, from != to else { return samples }
        let count = Int((Double(samples.count) * to / from).rounded())
        return (0..<count).map { index in
            let position = Double(index) * from / to
            let lower = min(Int(position), samples.count - 1)
            let upper = min(lower + 1, samples.count - 1)
            let fraction = Float(position - Double(lower))
            return samples[lower] * (1 - fraction) + samples[upper] * fraction
        }
    }
}

/// Finishes each word as the synthesizer says it finished speaking it.
/// On macOS 27 no empty buffer ends a word written to buffers: its last
/// holds a frame, and the delegate's `didFinish` comes after it, in
/// order. Apple doesn't document the thread (27.3 calls both on the main
/// thread), so nothing here is the main actor's. The words it waits for
/// are locked, which is why the `@unchecked Sendable` is sound.
private final class WordEnds: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let waiting = Mutex<[ObjectIdentifier: Collected]>([:])

    /// Finishes `collected` as `utterance` finishes.
    func expect(_ utterance: AVSpeechUtterance, _ collected: Collected) {
        waiting.withLock { $0[ObjectIdentifier(utterance)] = collected }
    }

    func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
    ) {
        waiting.withLock { $0.removeValue(forKey: ObjectIdentifier(utterance)) }?.finish()
    }
}

/// The samples of one word as the synthesizer hands them over, finished
/// once: as the synthesizer says it finished, by an empty buffer, or by
/// the time limit.
private final class Collected: @unchecked Sendable {
    private let state = Mutex<(samples: [Float], done: Bool)>(([], false))
    var onFinish: (@Sendable ([Float]?) -> Void)?

    func append(_ samples: [Float]) {
        state.withLock { $0.samples += samples }
    }

    func finish() {
        let samples = state.withLock { value -> [Float]? in
            guard !value.done else { return nil }
            value.done = true
            return value.samples
        }
        if let samples { onFinish?(samples) }
    }

    func fail() {
        let wasDone = state.withLock { value -> Bool in
            defer { value.done = true }
            return value.done
        }
        if !wasDone { onFinish?(nil) }
    }
}
