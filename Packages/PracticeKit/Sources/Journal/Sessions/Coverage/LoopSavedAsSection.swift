import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Marks every run of `person`'s over a plain loop of `song` over the
    /// same passage as `seconds`, each by its own leeway, as covering the
    /// section `sectionID` names: a loop since saved as that section, so
    /// its runs are charted as the section's, earlier days' too, and the
    /// summaries of each ended session's day are folded afresh. A run is
    /// `song`'s when its step played it: a review plays the song it
    /// reviews, whatever the session's. A section not of `song` is
    /// refused (``Failure/sectionUnknown``).
    public func markLoopRuns(
        over seconds: ClosedRange<Double>, ofSong song: SongID, for person: Person,
        asSection sectionID: SectionID
    ) throws {
        try write {
            guard let section = try sectionRecord(sectionID, of: try record(of: song)) else {
                throw Failure.sectionUnknown
            }
            let id = person.persistentModelID
            let loop = RepCoverage.Kind.loop.rawValue
            let reps = try context.fetch(
                FetchDescriptor<RepRecord>(
                    predicate: #Predicate {
                        $0.step.session.person.persistentModelID == id
                            && $0.coverageValue == loop
                    }))
            var days: Set<DayNumber> = []
            for rep in reps where rep.step.playedSong?.songID == song {
                guard rep.loop?.isSame(as: seconds) == true else { continue }
                rep.cover(.section, section: section)
                if rep.step.session.endedAt != nil { days.insert(rep.step.session.day) }
            }
            try rederive(person, on: days)
        }
    }
}
