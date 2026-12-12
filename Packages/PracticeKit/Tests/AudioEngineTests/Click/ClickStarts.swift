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
