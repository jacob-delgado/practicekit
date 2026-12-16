import Journal
import Practice

extension Journal {
    /// Each scale `person` has started, as the scale path weighs it: when
    /// it passed, when it was last reviewed, and its runs from memory.
    func scaleHistories(for person: Person) throws -> [ScaleHistory] {
        let runs = try scaleColdRuns(for: person)
        return try scaleProgress(for: person).values.sorted { $0.scaleID < $1.scaleID }.map {
            ScaleHistory(
                scaleID: $0.scaleID, passedAt: $0.passedAt, reviewedAt: $0.reviewedAt,
                coldRuns: (runs[$0.scaleID] ?? []).map { .init(at: $0.at, isClean: $0.isClean) })
        }
    }
}
