import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Marks every run of `person`'s over a plain loop of `song` over the
    /// same passage as `seconds`, each by its own leeway, as covering the
    /// section with identity `sectionID`, called `name`: a loop since
    /// saved as that section, so its runs are charted as the section's,
    /// earlier days' too.
    public func markLoopRuns(
        over seconds: ClosedRange<Double>, ofSong song: SongID, for person: Person,
        asSection sectionID: String, named name: String
    ) throws {
        try write {
            let id = person.persistentModelID
            let loop = RepCoverage.Kind.loop.rawValue
            let reps = try context.fetch(
                FetchDescriptor<RepRecord>(
                    predicate: #Predicate {
                        $0.step.session.person.persistentModelID == id
                            && $0.coverageValue == loop
                    }))
            for rep in reps where rep.step.session.songID == song {
                guard rep.loop?.isSame(as: seconds) == true else { continue }
                rep.coverage = .section(id: sectionID, name: name)
            }
        }
    }
}
