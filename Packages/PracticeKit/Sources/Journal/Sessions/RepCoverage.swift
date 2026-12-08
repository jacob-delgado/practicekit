import Foundation
import SwiftData

/// What a rep covered of its song. Only the whole song's reps make its
/// tempo line and its readiness; a section's make that section's line; a
/// plain loop's neither, since a loop is for working out a passage, not
/// measuring it.
public enum RepCoverage: Hashable, Sendable {
    /// The whole song, no loop: what a rep from before version 19 reads
    /// as, outside a step on one part.
    case wholeSong
    /// The section with identity `id` (its song section's), called `name`
    /// when the rep was played.
    case section(id: String, name: String)
    /// A loop over a stretch that isn't a section.
    case loop
}

/// A rep played over a loop: over a section when `sectionID` is set,
/// otherwise a plain loop. A rep without one covered the whole song, or in
/// a step on one part, that part.
@Model
public final class LoopedRep {
    /// The identity.
    public var id = UUID()
    /// The rep: a ``RepRecord/id``.
    public var repID = UUID()
    /// Whose rep: a ``Person/id``.
    public var personID = UUID()
    /// The section looped, by identity; nil for a plain loop.
    public var sectionID: String?
    /// The section's name when the rep was played.
    public var sectionName: String?

    /// `repID` was played over `section`, or a plain loop when nil.
    public init(repID: UUID, personID: UUID, section: (id: String, name: String)?) {
        self.repID = repID
        self.personID = personID
        sectionID = section?.id
        sectionName = section?.name
    }

    /// What the rep covered.
    var coverage: RepCoverage {
        if let sectionID { .section(id: sectionID, name: sectionName ?? "") } else { .loop }
    }
}

/// Version 19 adds ``LoopedRep``.
public enum JournalSchemaV19: VersionedSchema {
    /// 19.0.0.
    public static let versionIdentifier = Schema.Version(19, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV18.models + [LoopedRep.self]
    }
}

/// What reps covered: as recorded over a loop, or for a rep with nothing
/// recorded, as a step on one part says, which holds for reps from before
/// it was recorded too.
struct Coverages {
    let looped: [UUID: RepCoverage]
    let parts: [PartStep: RepCoverage]

    /// What `rep` covered, played in `step`, which plays the session's
    /// song: the loop recorded with it, even in a step on one part, where
    /// a loop made smaller is a plain one; otherwise the step's part, or
    /// the whole song.
    func of(_ rep: RepRecord, in step: SessionStep) -> RepCoverage {
        looped[rep.id] ?? parts[PartStep(step)] ?? .wholeSong
    }

    /// `step`'s reps in stretches played back to back over the same of the
    /// song, in order: a run in a row is one stretch's, so a run over
    /// something else ends it.
    func stretches(of step: SessionStep) -> [(coverage: RepCoverage, reps: [RepRecord])] {
        var stretches: [(coverage: RepCoverage, reps: [RepRecord])] = []
        for rep in step.orderedReps {
            let coverage = of(rep, in: step)
            if stretches.last?.coverage == coverage {
                stretches[stretches.count - 1].reps.append(rep)
            } else {
                stretches.append((coverage, [rep]))
            }
        }
        return stretches
    }
}

extension Journal {
    /// What each of `person`'s reps covered.
    func coverages(of person: Person) throws -> Coverages {
        let id = person.id
        let looped = try context.fetch(
            FetchDescriptor<LoopedRep>(predicate: #Predicate { $0.personID == id }))
        let details = try context.fetch(
            FetchDescriptor<StepDetail>(
                predicate: #Predicate { $0.personID == id && $0.item != nil }))
        return Coverages(looped: Self.byRep(looped), parts: Self.partSteps(of: details))
    }

    /// What each of `session`'s reps covered.
    func coverages(in session: PracticeSession) throws -> Coverages {
        let reps = session.orderedSteps.flatMap(\.orderedReps).map(\.id)
        let looped = try context.fetch(
            FetchDescriptor<LoopedRep>(predicate: #Predicate { reps.contains($0.repID) }))
        let id = session.id
        let details = try context.fetch(
            FetchDescriptor<StepDetail>(
                predicate: #Predicate { $0.sessionID == id && $0.item != nil }))
        return Coverages(looped: Self.byRep(looped), parts: Self.partSteps(of: details))
    }

    /// `session`'s reps step by step, apart by what each covered, in the
    /// order each first was played. A step that doesn't play the session's
    /// song covers nothing of it (nil), its reps together.
    public func repsByCoverage(in session: PracticeSession) throws -> [CoveredReps] {
        let coverages = try coverages(in: session)
        return session.orderedSteps.flatMap { step in
            guard step.playsTheSessionsSong else {
                return [CoveredReps(step: step, coverage: nil, reps: step.orderedReps)]
            }
            var groups: [CoveredReps] = []
            for rep in step.orderedReps {
                let coverage = coverages.of(rep, in: step)
                if let place = groups.firstIndex(where: { $0.coverage == coverage }) {
                    groups[place].reps.append(rep)
                } else {
                    groups.append(CoveredReps(step: step, coverage: coverage, reps: [rep]))
                }
            }
            return groups
        }
    }

    private static func byRep(_ looped: [LoopedRep]) -> [UUID: RepCoverage] {
        Dictionary(looped.map { ($0.repID, $0.coverage) }, uniquingKeysWith: { first, _ in first })
    }

    /// The steps with an item of `details`, by place, each as the section
    /// its item is when the step plays the session's song: a step on one
    /// part, named in its detail after the song's name ("Song A, Chorus").
    private static func partSteps(of details: [StepDetail]) -> [PartStep: RepCoverage] {
        details.reduce(into: [:]) { parts, detail in
            guard let item = detail.item else { return }
            let name = detail.title.components(separatedBy: ", ").last ?? detail.title
            parts[PartStep(sessionID: detail.sessionID, order: detail.order)] = .section(
                id: item, name: name)
        }
    }

    /// Keeps what `rep` covered, by `step`'s person, unless the whole song.
    func markCoverage(_ coverage: RepCoverage, of rep: RepRecord, in step: SessionStep) {
        guard let personID = step.session?.person?.id else { return }
        switch coverage {
        case .wholeSong:
            return
        case .section(let id, let name):
            context.insert(LoopedRep(repID: rep.id, personID: personID, section: (id, name)))
        case .loop:
            context.insert(LoopedRep(repID: rep.id, personID: personID, section: nil))
        }
    }

    /// Removes `person`'s looped reps, with the person.
    func removeLoopedReps(of person: Person) throws {
        let id = person.id
        try context.delete(model: LoopedRep.self, where: #Predicate { $0.personID == id })
    }
}

/// Reps of one step that covered the same of its song.
public struct CoveredReps {
    /// The step they were played in.
    public let step: SessionStep
    /// What they covered; nil in a step that doesn't play the session's
    /// song.
    public let coverage: RepCoverage?
    /// The reps, in the order played.
    public fileprivate(set) var reps: [RepRecord]
}

/// A step by its session and place, to match a step against its detail.
struct PartStep: Hashable {
    let sessionID: UUID
    let order: Int

    init(sessionID: UUID, order: Int) {
        self.sessionID = sessionID
        self.order = order
    }

    /// `step`'s place, or a place no detail has when it has no session.
    init(_ step: SessionStep) {
        self.init(sessionID: step.session?.id ?? UUID(), order: step.order)
    }
}
