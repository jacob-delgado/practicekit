import Foundation
import Journal
import Practice

/// Songs and scales by stage, for Progress's chart.
extension ProgressModel {
    /// A stage and how many are in it.
    struct Stage: Identifiable {
        let name: String
        let count: Int
        var id: String { name }
    }

    /// The scale path's scales by stage: not started, part of the gate
    /// passed, passed, and passed again later, its latest run from memory
    /// since clean (``ScaleHistory/isPassedAgainLater``), where a review
    /// counted a miss alike: "Reviewed" left a student asking by whom, and
    /// "Passed → Reviewed" read backward. Empty until a scale is begun.
    static func scaleStages(
        _ progress: [String: ScaleProgress], histories: [ScaleHistory]
    ) -> [Stage] {
        guard !progress.isEmpty else { return [] }
        let all = Set(ScalePath.beginner.map(\.id))
        let begun = progress.values.filter { all.contains($0.scaleID) }
        let again = Set(histories.filter(\.isPassedAgainLater).map(\.scaleID))
        let reviewed = begun.filter { $0.passedAt != nil && again.contains($0.scaleID) }.count
        let passed = begun.filter { $0.passedAt != nil }.count - reviewed
        let started = begun.filter { $0.passedAt == nil && !$0.partsPassed.isEmpty }.count
        return [
            Stage(name: "Not Started", count: all.count - passed - reviewed - started),
            Stage(name: "Started", count: started),
            Stage(name: "Passed", count: passed),
            Stage(name: "Passed Again Later", count: reviewed),
        ]
    }
}
