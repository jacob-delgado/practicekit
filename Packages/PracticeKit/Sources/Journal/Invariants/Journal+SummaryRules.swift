import Foundation
import SwiftData

/// The rules of the derived rows: the day summaries' one row for each
/// key and the faces their columns keep, and every derived row or column
/// what its person's ended sessions fold to.
extension Journal {
    static var summaryRules: [InvariantRule] {
        [
            .key(SongDaySummary.self, "(person, song, dayValue)") {
                [$0.person.persistentModelID, $0.song.persistentModelID, $0.dayValue]
            },
            .key(SectionDaySummary.self, "(person, song, sectionID, dayValue)") {
                [
                    $0.person.persistentModelID, $0.song.persistentModelID, $0.sectionID,
                    $0.dayValue,
                ]
            },
            .face("practiced", of: SongDaySummary.self, songDayNotPracticed),
            .face("coldRun", of: SongDaySummary.self, songDayColdRunBroken),
            .face("speeds", of: SectionDaySummary.self, sectionDayWithNoSpeed),
            summariesMatchTheirSessions("SongDaySummary") { $0.songs.count },
            summariesMatchTheirSessions("SectionDaySummary") { $0.sections.count },
            sectionDayOfItsSong,
            reviewFactsMatchTheirRuns,
        ]
    }

    /// Each song's progress keeps what its person's runs through of it,
    /// in every ended session, fold to from scratch, read whole. Walks
    /// every person's history, but for someone being removed.
    private static var reviewFactsMatchTheirRuns: InvariantRule {
        InvariantRule(name: "derived SongProgress", walksRows: true) { context in
            let removed = try context.fetch(FetchDescriptor<RemovedPerson>()).map(\.id)
            let people = try context.fetch(
                FetchDescriptor<Person>(predicate: #Predicate { !removed.contains($0.id) }))
            return try people.reduce(0) { count, person in
                let personID = person.persistentModelID
                let sessions = try withReps(endedSessions(of: personID, on: .ever), in: context)
                let runs = Dictionary(
                    grouping: RunFacts.oldestFirst(in: sessions.flatMap(\.orderedSteps)),
                    by: \.song)
                let rows = try context.fetch(
                    FetchDescriptor<SongProgress>(
                        predicate: #Predicate { $0.person.persistentModelID == personID }))
                return count
                    + rows.count { row in
                        ReviewFold.fromScratch(
                            newestFirst: (runs[row.songID] ?? []).reversed(),
                            since: row.cameIntoCanPlayAt) != row.reviewFacts
                    }
            }
        }
    }

    /// A section's summary names a section of its song, retired or not:
    /// a section history names is retired, never deleted. Walks every
    /// summary, but those of someone being removed.
    private static var sectionDayOfItsSong: InvariantRule {
        InvariantRule(name: "song SectionDaySummary.sectionID", walksRows: true) { context in
            let removed = try context.fetch(FetchDescriptor<RemovedPerson>()).map(\.id)
            let beingRemoved = try context.fetchIdentifiers(
                FetchDescriptor<Person>(predicate: #Predicate { removed.contains($0.id) }))
            let songOfSection = Dictionary(
                try context.fetch(FetchDescriptor<SectionRecord>()).map {
                    ($0.id, $0.song.persistentModelID)
                },
                uniquingKeysWith: { first, _ in first })
            let rows = try context.fetch(
                FetchDescriptor(
                    predicate: LinkPredicate.rows(
                        whose: \SectionDaySummary.person, isNotAmong: beingRemoved)))
            return rows.count { songOfSection[$0.sectionID] != $0.song.persistentModelID }
        }
    }

    /// A last speed implies practiced: a day with a speed, a pass or a
    /// cold run is a day the song was practiced, and a day neither
    /// practiced nor run through has no row.
    private static var songDayNotPracticed: [Predicate<SongDaySummary>] {
        [
            #Predicate { !$0.practiced && !$0.ranThrough },
            #Predicate { !$0.practiced && $0.heldSpeed != nil },
            #Predicate { !$0.practiced && $0.fastestSpeed != nil },
            #Predicate { !$0.practiced && $0.bestSpeed != nil },
            #Predicate { !$0.practiced && $0.lastSpeed != nil },
            #Predicate { !$0.practiced && $0.coldRunSpeed != nil },
            #Predicate { !$0.practiced && $0.coldRanOverAPart },
            #Predicate { !$0.practiced && $0.passed },
        ]
    }

    /// A cold run's facts only with its speed.
    private static var songDayColdRunBroken: [Predicate<SongDaySummary>] {
        [
            #Predicate {
                $0.coldRunSpeed == nil
                    && ($0.coldRunClean || $0.coldRunGuitarOff || $0.coldRunKeyShifted)
            }
        ]
    }

    /// A section's day has at least one of its speeds.
    private static var sectionDayWithNoSpeed: [Predicate<SectionDaySummary>] {
        [#Predicate { $0.heldSpeed == nil && $0.fastestSpeed == nil && $0.bestSpeed == nil }]
    }

    /// The rows of the model `name` are what each person's ended sessions
    /// fold to, as `rows` counts a person's differing keys of it: one
    /// missing, one left over, or one whose facts differ. Walks every
    /// person's history, but for someone being removed.
    private static func summariesMatchTheirSessions(
        _ name: String, _ rows: @escaping @MainActor (DifferingDays) -> Int
    ) -> InvariantRule {
        InvariantRule(name: "derived \(name)", walksRows: true) { context in
            let removed = try context.fetch(FetchDescriptor<RemovedPerson>()).map(\.id)
            let people = try context.fetch(
                FetchDescriptor<Person>(predicate: #Predicate { !removed.contains($0.id) }))
            return try people.reduce(0) { count, person in
                let personID = person.persistentModelID
                let sessions = try withReps(endedSessions(of: personID, on: .ever), in: context)
                let kept = try keptDaySummaries(of: personID, on: .ever, in: context)
                return count + rows(daySummaries(of: sessions).differing(from: kept))
            }
        }
    }
}
