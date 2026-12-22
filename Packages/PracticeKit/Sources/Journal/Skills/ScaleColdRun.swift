import Foundation
import SwiftData

/// One run of a passed scale from memory, judged clean or missed: a check
/// in the days after it passed, or the first run of its weekly review
/// (docs/design.md, *Guided step views*). Not a session's rep: the scale
/// step's reps count toward the scale it works on, which may be another.
@Model
final class ScaleColdRun {
    /// The identity.
    var id = UUID()
    /// The progress on the scale it ran.
    var progress: ScaleProgress
    /// When it was played.
    var playedAt = Date.distantPast
    /// Whether it was clean.
    var isClean = false
    /// The part of its gate a miss that slipped put back to pass again;
    /// nil for any other run.
    var relearnedPart: String?

    /// A run of `progress`'s scale from memory at `date`, clean or not; a
    /// slip puts `relearnedPart` back to pass again.
    init(of progress: ScaleProgress, at date: Date, clean: Bool, relearnedPart: String? = nil) {
        self.progress = progress
        playedAt = date
        isClean = clean
        self.relearnedPart = relearnedPart
    }
}

/// A run of a passed scale from memory: a plain value of ``ScaleColdRun``.
public struct ColdRunPlayed: Equatable, Sendable {
    /// The scale, as the scale path names it.
    public let scaleID: String
    /// When it was played.
    public let at: Date
    /// Whether it was clean.
    public let isClean: Bool
    /// The part a miss that slipped put back to pass again; nil for any
    /// other run.
    public let relearnedPart: String?

    /// A run of `scaleID` played `at`, clean or not, a slip putting
    /// `relearnedPart` back.
    public init(scaleID: String, at: Date, isClean: Bool, relearnedPart: String? = nil) {
        self.scaleID = scaleID
        self.at = at
        self.isClean = isClean
        self.relearnedPart = relearnedPart
    }
}

extension Journal {
    /// Records that `person` played the passed scale `scaleID` once from
    /// memory at `date`, clean or not: it was reviewed then. Throws
    /// ``Failure/scaleNotStarted`` when they never started it.
    public func recordColdRun(
        of scaleID: String, clean: Bool, for person: Person, at date: Date
    ) throws {
        try write {
            let progress = try startedProgress(on: scaleID, for: person)
            context.insert(ScaleColdRun(of: progress, at: date, clean: clean))
        }
    }

    /// Records that `person` missed the passed scale `scaleID` from memory
    /// at `date` once too often: it is passed no longer, with `part` of
    /// its gate to pass again, in one save. When each part passed stays,
    /// so the Journal's past weeks don't change. Throws
    /// ``Failure/scaleNotStarted`` when they never started it.
    public func recordSlip(
        of scaleID: String, relearning part: String, for person: Person, at date: Date
    ) throws {
        try write {
            let progress = try startedProgress(on: scaleID, for: person)
            context.insert(ScaleColdRun(of: progress, at: date, clean: false, relearnedPart: part))
            progress.passedAt = nil
        }
    }

    /// Every run from memory `person` has played, by scale, oldest first.
    public func scaleColdRuns(for person: Person) throws -> [String: [ColdRunPlayed]] {
        let id = person.persistentModelID
        let runs = try context.fetch(
            FetchDescriptor<ScaleColdRun>(
                predicate: #Predicate { $0.progress.person.persistentModelID == id },
                sortBy: [SortDescriptor(\.playedAt)]))
        return Dictionary(grouping: runs.map(ColdRunPlayed.init), by: \.scaleID)
    }

    /// Every run from memory of `person`'s that slipped, putting a part of
    /// its scale's gate back to pass again, oldest first: one fetch of
    /// those runs alone, where reading every run to find them read years
    /// of clean checks for nothing.
    public func scaleSlips(for person: Person) throws -> [ColdRunPlayed] {
        let id = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<ScaleColdRun>(
                predicate: #Predicate {
                    $0.progress.person.persistentModelID == id && $0.relearnedPart != nil
                },
                sortBy: [SortDescriptor(\.playedAt)])
        ).map(ColdRunPlayed.init)
    }

    /// `person`'s progress on `scaleID`, which a run from memory needs.
    private func startedProgress(on scaleID: String, for person: Person) throws -> ScaleProgress {
        guard let progress = try progress(on: scaleID, for: person) else {
            throw Failure.scaleNotStarted
        }
        return progress
    }
}

extension ColdRunPlayed {
    /// `run`'s values.
    init(_ run: ScaleColdRun) {
        self.init(
            scaleID: run.progress.scaleID, at: run.playedAt, isClean: run.isClean,
            relearnedPart: run.relearnedPart)
    }
}
