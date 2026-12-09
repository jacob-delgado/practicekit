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
    /// The click alone, the song's separated tracks gone: practice of its
    /// part, but not playing it with the song, so no tempo of the song's
    /// and no cold run toward playing it alone.
    case clickAlone

    /// Whether the two cover the same: a section by its identity, whatever
    /// it was called, so a section renamed mid-run is still one run's.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.wholeSong, .wholeSong), (.loop, .loop), (.clickAlone, .clickAlone): true
        case (.section(let left, _), .section(let right, _)): left == right
        default: false
        }
    }

    /// Hashes what ``==`` compares.
    public func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        if case .section(let id, _) = self { hasher.combine(id) }
    }
}

/// What a rep of a step on the session's song covered, kept beside it: the
/// whole song, a section or a plain loop. A rep from before version 19 has
/// none, and covered the whole song, or in a step on one part, that part.
@Model
public final class CoveredRep {
    /// The identity.
    public var id = UUID()
    /// The rep: a ``RepRecord/id``.
    public var repID = UUID()
    /// Whose rep: a ``Person/id``.
    public var personID = UUID()
    /// What it covered: "song", "section", "loop" or "click".
    public var kind = "loop"
    /// The section, by identity, when it covered one.
    public var sectionID: String?
    /// The section's name when the rep was played.
    public var sectionName: String?

    /// `repID` of `personID` covered `coverage`.
    public init(repID: UUID, personID: UUID, coverage: RepCoverage) {
        self.repID = repID
        self.personID = personID
        kind = coverage.kind
        if case .section(let id, let name) = coverage {
            sectionID = id
            sectionName = name
        }
    }

    /// What the rep covered.
    var coverage: RepCoverage {
        RepCoverage(kind: kind, sectionID: sectionID, sectionName: sectionName)
    }
}

extension RepCoverage {
    /// What kind of coverage it is, as ``CoveredRep`` and a backup keep it.
    var kind: String {
        switch self {
        case .wholeSong: "song"
        case .section: "section"
        case .loop: "loop"
        case .clickAlone: "click"
        }
    }

    /// The coverage kept as `kind`, with a section's identity and name; a
    /// plain loop for a kind it doesn't know, or a section without its
    /// identity.
    init(kind: String, sectionID: String?, sectionName: String?) {
        switch (kind, sectionID) {
        case ("song", _): self = .wholeSong
        case ("section", let id?): self = .section(id: id, name: sectionName ?? "")
        case ("click", _): self = .clickAlone
        default: self = .loop
        }
    }
}

/// Version 19 adds ``CoveredRep``.
public enum JournalSchemaV19: VersionedSchema {
    /// 19.0.0.
    public static let versionIdentifier = Schema.Version(19, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV18.models + [CoveredRep.self]
    }
}

/// What reps covered: as recorded with each, or for a rep from before
/// that was, as a step on one part says.
struct Coverages {
    let looped: [UUID: RepCoverage]
    let parts: [PartStep: RepCoverage]
    /// The loop each rep over one was played over, when kept.
    var loops: [UUID: RepLoop] = [:]

    /// What `rep` covered, played in `step`, which plays the session's
    /// song: as recorded with it, even in a step on one part, where a loop
    /// made smaller is a plain one and no loop is the whole song; for a
    /// rep from before that, the step's part, or the whole song.
    func of(_ rep: RepRecord, in step: SessionStep) -> RepCoverage {
        looped[rep.id] ?? own(of: step)
    }

    /// What `step`, on the session's song, works on: its part, or the
    /// whole song.
    func own(of step: SessionStep) -> RepCoverage {
        parts[PartStep(step)] ?? .wholeSong
    }

    /// `step`'s reps in stretches played back to back over the same of the
    /// song, in order: a run in a row is one stretch's, so a run over
    /// something else ends it, a plain loop over another passage too.
    func stretches(of step: SessionStep) -> [Stretch] {
        var stretches: [Stretch] = []
        for rep in step.orderedReps {
            let coverage = of(rep, in: step)
            let loop = loops[rep.id]
            if let last = stretches.last, last.coverage == coverage,
                coverage != .loop || Self.isSame(last.loop, loop)
            {
                // A section by its name when last played.
                stretches[stretches.count - 1].coverage = coverage
                stretches[stretches.count - 1].reps.append(rep)
            } else {
                stretches.append(Stretch(coverage: coverage, loop: loop, reps: [rep]))
            }
        }
        return stretches
    }

    /// Whether a run over `later` goes on from one over `earlier`: the
    /// same passage, or either from before loops were kept.
    private static func isSame(_ earlier: RepLoop?, _ later: RepLoop?) -> Bool {
        guard let earlier, let later else { return true }
        return earlier.isSame(as: later.seconds)
    }

    /// Reps played back to back over the same, and the loop the first was
    /// played over.
    struct Stretch {
        var coverage: RepCoverage
        let loop: RepLoop?
        var reps: [RepRecord]
    }
}

extension Journal {
    /// What each of `person`'s reps covered.
    func coverages(of person: Person) throws -> Coverages {
        let id = person.id
        let looped = try context.fetch(
            FetchDescriptor<CoveredRep>(predicate: #Predicate { $0.personID == id }))
        let details = try context.fetch(
            FetchDescriptor<StepDetail>(
                predicate: #Predicate { $0.personID == id && $0.item != nil }))
        return Coverages(looped: Self.byRep(looped), parts: Self.partSteps(of: details))
    }

    /// What each of `sessions`' reps covered, read at once.
    func coverages(in sessions: [PracticeSession]) throws -> Coverages {
        let reps = sessions.flatMap { $0.orderedSteps.flatMap(\.orderedReps) }.map(\.id)
        let looped = try context.fetch(
            FetchDescriptor<CoveredRep>(predicate: #Predicate { reps.contains($0.repID) }))
        let ids = sessions.map(\.id)
        let details = try context.fetch(
            FetchDescriptor<StepDetail>(
                predicate: #Predicate { ids.contains($0.sessionID) && $0.item != nil }))
        return Coverages(
            looped: Self.byRep(looped), parts: Self.partSteps(of: details),
            loops: try loops(of: reps))
    }

    /// `sessions`' reps session by session and step by step, in stretches
    /// played back to back over the same of the song, in order: a run in
    /// a row is one stretch's. A step that doesn't play its session's song
    /// covers nothing of it (nil), its reps one stretch.
    public func stretches(in sessions: [PracticeSession]) throws -> [CoveredReps] {
        let coverages = try coverages(in: sessions)
        return sessions.flatMap(\.orderedSteps).flatMap { step in
            guard step.playsTheSessionsSong else {
                return [
                    CoveredReps(
                        step: step, coverage: nil, loop: nil, reps: step.orderedReps,
                        isStepsOwn: true)
                ]
            }
            let own = coverages.own(of: step)
            return coverages.stretches(of: step).map {
                CoveredReps(
                    step: step, coverage: $0.coverage, loop: $0.loop, reps: $0.reps,
                    isStepsOwn: $0.coverage == own || $0.coverage == .wholeSong)
            }
        }
    }

    private static func byRep(_ looped: [CoveredRep]) -> [UUID: RepCoverage] {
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

    /// Keeps what `rep` covered, by `step`'s person: in a step on the
    /// session's song, whatever it was; elsewhere, only a loop.
    func markCoverage(_ coverage: RepCoverage, of rep: RepRecord, in step: SessionStep) {
        guard let personID = step.session?.person?.id,
            coverage != .wholeSong || step.playsTheSessionsSong
        else { return }
        context.insert(CoveredRep(repID: rep.id, personID: personID, coverage: coverage))
    }

    /// Removes what `person`'s reps covered, with the person.
    func removeCoveredReps(of person: Person) throws {
        let id = person.id
        try context.delete(model: CoveredRep.self, where: #Predicate { $0.personID == id })
    }
}

/// Reps of one step played back to back over the same of its song.
public struct CoveredReps {
    /// The step they were played in.
    public let step: SessionStep
    /// What they covered; nil in a step that doesn't play the session's
    /// song.
    public let coverage: RepCoverage?
    /// The loop the first was played over, over a section or a plain loop;
    /// nil for a rep from before loops were kept.
    public let loop: RepLoop?
    /// The reps, in the order played.
    public let reps: [RepRecord]
    /// Whether they were over what passes the step: its song, or its part
    /// or the whole song in a step on a part. Every rep of a step that
    /// doesn't play the session's song is.
    public let isStepsOwn: Bool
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
