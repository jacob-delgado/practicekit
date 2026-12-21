import Foundation
import SwiftData

/// A scale as a person stands with it, read as values for the scale path:
/// when it passed and was last reviewed, the parts of its gate passed,
/// and only its newest runs from memory, which are all the path's checks
/// weigh.
public struct ScaleFacts: Equatable, Sendable {
    /// The scale, as the scale path names it.
    public let scaleID: String
    /// When every part was passed; nil while it is not.
    public let passedAt: Date?
    /// When it was last reviewed: its latest run from memory since it
    /// passed; nil while it is not passed, or not run since.
    public let reviewedAt: Date?
    /// The parts of its gate passed, by name: each whose latest pass
    /// comes after the latest slip that put it back.
    public let partsPassed: Set<String>
    /// Its newest runs from memory, oldest first: as many as were asked
    /// for, or every one when it has fewer.
    public let newestRuns: [ColdRunPlayed]
}

extension Journal {
    /// Each scale `person` has started, by scale, with its newest `runs`
    /// runs from memory, and at least the newest, which says when it was
    /// last reviewed: what the scale step, Today and Progress read of
    /// scales. Its progress and passes are one fetch, then each scale's
    /// newest runs and its slips a fetch each by its progress; the runs
    /// before are never read, so the read stays one size however long the
    /// person keeps reviewing.
    public func scaleFacts(
        for person: Person, newestRuns runs: Int
    ) throws -> [String: ScaleFacts] {
        let id = person.persistentModelID
        var descriptor = FetchDescriptor<ScaleProgress>(
            predicate: #Predicate { $0.person.persistentModelID == id })
        descriptor.relationshipKeyPathsForPrefetching = [\.passes]
        var facts: [String: ScaleFacts] = [:]
        for progress in try context.fetch(descriptor) where facts[progress.scaleID] == nil {
            facts[progress.scaleID] = try self.facts(of: progress, newestRuns: max(runs, 1))
        }
        return facts
    }

    /// `progress`'s facts, with its newest `runs` runs from memory.
    private func facts(of progress: ScaleProgress, newestRuns runs: Int) throws -> ScaleFacts {
        let progressID = progress.persistentModelID
        var newest = FetchDescriptor<ScaleColdRun>(
            predicate: #Predicate { $0.progress.persistentModelID == progressID },
            sortBy: [SortDescriptor(\.playedAt, order: .reverse)])
        newest.fetchLimit = runs
        let played = try context.fetch(newest).reversed().map {
            ColdRunPlayed(
                scaleID: progress.scaleID, at: $0.playedAt, isClean: $0.isClean,
                relearnedPart: $0.relearnedPart)
        }
        let slips = try context.fetch(
            FetchDescriptor<ScaleColdRun>(
                predicate: #Predicate {
                    $0.progress.persistentModelID == progressID && $0.relearnedPart != nil
                }))
        let reviewedAt = progress.passedAt.flatMap { passed in
            played.last.flatMap { $0.at >= passed ? $0.at : nil }
        }
        return ScaleFacts(
            scaleID: progress.scaleID, passedAt: progress.passedAt, reviewedAt: reviewedAt,
            partsPassed: ScaleProgress.partsPassed(passes: progress.passes ?? [], slips: slips),
            newestRuns: played)
    }
}
