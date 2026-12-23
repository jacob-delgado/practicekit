import Metronome

/// The frames of `output` where a click starts out of silence: a sample
/// sounding after one that doesn't, at least 2,000 frames after the last
/// start, so a click whose wave touches zero is found once.
func clickStarts(in output: [Float]) -> [Int] {
    output.indices.filter { output[$0] != 0 && ($0 == 0 || output[$0 - 1] == 0) }
        .reduce(into: [Int]()) { found, frame in
            if let last = found.last, frame - last < 2_000 { return }
            found.append(frame)
        }
}

/// The frames of `output` where a click starts (``clickStarts(in:)``)
/// that isn't one click alone: anything but one click's samples, as the
/// song's click sounds them at full level, then silence to the 2,000th
/// frame, as far as `output` goes. Two clicks at once, or within 2,000
/// frames, found as one start, show here.
func startsNotOneClick(in output: [Float], sampleRate: Double) -> [Int] {
    let sounds = ClickSounds(sampleRate: sampleRate)
    let voices = [true, false].map { sounds.samples(of: .click, accented: $0) }
    return clickStarts(in: output).filter { start in
        !voices.contains { voice in
            let end = min(start + voice.count, output.count)
            let sounded = zip(output[start..<end], voice).allSatisfy { abs($0 - $1) <= 1e-6 }
            return sounded && output[end..<min(start + 2_000, output.count)].allSatisfy { $0 == 0 }
        }
    }
}
