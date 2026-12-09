import Foundation
import SwiftData

extension Journal {
    /// Marks the last `count` runs of `step` as covering the section with
    /// identity `id`, called `name`: runs over a plain loop since saved as
    /// that section, so they're charted as its. Only runs over a plain
    /// loop are marked, back from the last: a run that covered anything
    /// else stops it, and the runs before that stay as they were.
    public func markLoopRuns(
        last count: Int, of step: SessionStep, asSection id: String, named name: String
    ) throws {
        let reps = step.orderedReps.suffix(max(count, 0)).map(\.id)
        let marks = try context.fetch(
            FetchDescriptor<CoveredRep>(predicate: #Predicate { reps.contains($0.repID) }))
        let byRep = Dictionary(
            marks.map { ($0.repID, $0) }, uniquingKeysWith: { first, _ in first })
        let section = RepCoverage.section(id: id, name: name)
        for rep in reps.reversed() {
            guard let mark = byRep[rep], mark.coverage == .loop else { break }
            mark.kind = section.kind
            mark.sectionID = id
            mark.sectionName = name
        }
        try commit()
    }
}
