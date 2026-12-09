import Journal
import Practice

extension Journal {
    /// Each scale `person` has started or played from memory, as the scale
    /// path weighs it: when it passed, when it was last reviewed, and its
    /// runs from memory.
    func scaleHistories(for person: Person) throws -> [ScaleHistory] {
        let progress = try scaleProgress(for: person)
        let runs = try scaleColdRuns(for: person)
        return Set(progress.keys).union(runs.keys).sorted().map { id in
            ScaleHistory(
                scaleID: id, passedAt: progress[id]?.passedAt,
                reviewedAt: progress[id]?.reviewedAt,
                coldRuns: (runs[id] ?? []).map { .init(at: $0.at, isClean: $0.isClean) })
        }
    }
}
