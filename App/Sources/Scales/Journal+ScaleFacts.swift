import Journal
import Practice

extension Journal {
    /// Each scale `person` has started, by scale, with only the newest
    /// runs from memory the scale path's checks under `rules` weigh
    /// (``ScaleHistory/runsWeighed(rules:)``): the one read of scales the
    /// scale step, Today and Progress make.
    func scaleFacts(for person: Person, rules: PracticeRules) throws -> [String: ScaleFacts] {
        try scaleFacts(for: person, newestRuns: ScaleHistory.runsWeighed(rules: rules))
    }
}

extension Dictionary where Key == String, Value == ScaleFacts {
    /// The scales as the scale path weighs them, in order of their ids.
    var histories: [ScaleHistory] {
        values.sorted { $0.scaleID < $1.scaleID }.map {
            ScaleHistory(
                scaleID: $0.scaleID, passedAt: $0.passedAt, reviewedAt: $0.reviewedAt,
                coldRuns: $0.newestRuns.map { .init(at: $0.at, isClean: $0.isClean) })
        }
    }

    /// The ids of the scales passed.
    var passed: Set<String> { Set(filter { $0.value.passedAt != nil }.keys) }
}
