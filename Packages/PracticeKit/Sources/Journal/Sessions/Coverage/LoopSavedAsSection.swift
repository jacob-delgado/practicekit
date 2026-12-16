import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Marks every run of `person`'s over a plain loop of `song` over the
    /// same passage as `seconds`, each by its own
    /// leeway, as covering the section with identity `id`, called `name`:
    /// a loop since saved as that section, so its runs are charted as the
    /// section's, earlier days' too. A run from before loops were kept
    /// stays as it was.
    public func markLoopRuns(
        over seconds: ClosedRange<Double>, ofSong song: SongID, for person: Person,
        asSection id: String, named name: String
    ) throws {
        try write {
            let personID = person.id
            let looped = try context.fetch(
                FetchDescriptor<LoopedRep>(predicate: #Predicate { $0.personID == personID })
            )
            .filter { $0.loop.isSame(as: seconds) }
            let reps = try songReps(of: Set(looped.map(\.repID)), ofSong: song)
            let marks = try context.fetch(
                FetchDescriptor<CoveredRep>(predicate: #Predicate { reps.contains($0.repID) }))
            let section = RepCoverage.section(id: id, name: name)
            for mark in marks where mark.coverage == .loop {
                mark.kind = section.kind
                mark.sectionID = id
                mark.sectionName = name
            }
        }
    }

    /// Those of `reps` played in a session on `song`.
    private func songReps(of reps: Set<UUID>, ofSong song: SongID) throws -> [UUID] {
        let ids = Array(reps)
        return try context.fetch(
            FetchDescriptor<RepRecord>(predicate: #Predicate { ids.contains($0.id) })
        )
        .filter { $0.step?.session?.songID == song }
        .map(\.id)
    }
}
