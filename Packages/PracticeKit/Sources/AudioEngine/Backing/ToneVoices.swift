import Foundation

/// The reference tone's voices, on the render thread: each sound handed
/// over plays in a voice of its own, and as it starts, every sound before
/// it dies away over 50 ms, as a guitarist's last note does under the
/// next, rather than stopping dead, which clicked. A stop lets them all
/// die away the same way.
///
/// Four voices, kept inline, so rendering never allocates: a sound dies
/// away within 50 ms of the next, so a fifth would be needed only for
/// four sounds started within 50 ms of each other. Then the voice dying
/// longest is taken, cut where it had got to.
struct ToneVoices {
    /// A sound, and where it has got to: the samples it holds are the
    /// main actor's too, kept until the render thread lets them go
    /// (`ReferenceTone`), so dropping one here never frees them.
    private struct Sound {
        let held: ToneSamples
        var samples: [Float] { held.samples }
        /// The order that started it, which only grows.
        let number: Int
        var next = 0
    }

    private enum Voice {
        case silent
        case ringing(Sound)
        /// Dying away: `step` of the damping's frames gone.
        case dying(Sound, step: Int)

        var number: Int? {
            switch self {
            case .silent: nil
            case .ringing(let sound), .dying(let sound, _): sound.number
            }
        }
    }

    private var voices = InlineArray<4, Voice>(repeating: .silent)
    /// How many frames a sound takes to die away.
    private let dampFrames: Int

    /// Voices for sounds at `sampleRate`, dying away over 50 ms.
    init(sampleRate: Double) {
        dampFrames = max(Int(sampleRate / 20), 1)
    }

    /// The number of the oldest order still sounding, if any.
    var oldest: Int? {
        var oldest: Int?
        for index in voices.indices {
            if let number = voices[index].number { oldest = min(oldest ?? number, number) }
        }
        return oldest
    }

    /// Starts `samples`, ordered `number`, from the next frame rendered,
    /// every other sound dying away under it.
    mutating func start(_ samples: ToneSamples, number: Int) {
        dieAway()
        voices[freeVoice()] = .ringing(Sound(held: samples, number: number))
    }

    /// Lets every sound die away.
    mutating func dieAway() {
        for index in voices.indices {
            if case .ringing(let sound) = voices[index] { voices[index] = .dying(sound, step: 0) }
        }
    }

    /// Fills `output` with every voice's sound, mixed.
    mutating func render(into output: UnsafeMutableBufferPointer<Float>) {
        output.update(repeating: 0)
        for index in voices.indices {
            voices[index] = rendered(voices[index], into: output)
        }
    }

    /// `voice` added into `output`, and where that leaves it.
    private func rendered(_ voice: Voice, into output: UnsafeMutableBufferPointer<Float>) -> Voice {
        switch voice {
        case .silent:
            return .silent
        case .ringing(var sound):
            let frames = min(output.count, sound.samples.count - sound.next)
            sound.samples.withUnsafeBufferPointer { samples in
                for frame in 0..<frames { output[frame] += samples[sound.next + frame] }
            }
            sound.next += frames
            return sound.next < sound.samples.count ? .ringing(sound) : .silent
        case .dying(var sound, var step):
            let frames = min(output.count, sound.samples.count - sound.next, dampFrames - step)
            sound.samples.withUnsafeBufferPointer { samples in
                for frame in 0..<frames {
                    output[frame] += samples[sound.next + frame] * gain(atStep: step + frame + 1)
                }
            }
            sound.next += frames
            step += frames
            return sound.next < sound.samples.count && step < dampFrames
                ? .dying(sound, step: step) : .silent
        }
    }

    /// How loud a sound dying away is `step` frames in: from whole to
    /// silent along a raised cosine, as `PluckedString` damps its end.
    private func gain(atStep step: Int) -> Float {
        Float(0.5 * (1 + cos(Double.pi * Double(step) / Double(dampFrames))))
    }

    /// A silent voice, or else the one dying longest.
    private func freeVoice() -> Int {
        var chosen = 0
        var longest = -1
        for index in voices.indices {
            switch voices[index] {
            case .silent: return index
            case .dying(_, let step) where step > longest: (chosen, longest) = (index, step)
            case .ringing, .dying: continue
            }
        }
        return chosen
    }
}
