import Foundation
import SwiftData

/// How long one step of a session was planned for and how long it took,
/// pauses left out: what Progress counts as early, on time or over.
@Model
public final class StepTime {
    /// The identity.
    public var id = UUID()
    /// Whose session: a ``Person/id``.
    public var personID = UUID()
    /// The session: a ``PracticeSession/id``.
    public var sessionID = UUID()
    /// The step's place in the session, from 0.
    public var order = 0
    /// What the step was, as a `StepKind` raw value.
    public var kind = ""
    /// Seconds planned.
    public var plannedSeconds = 0.0
    /// Seconds spent in it.
    public var actualSeconds = 0.0

    /// Step `order` of `sessionID`: `kind`, planned and actual seconds.
    public init(
        personID: UUID, sessionID: UUID, order: Int, kind: String, plannedSeconds: Double,
        actualSeconds: Double
    ) {
        self.personID = personID
        self.sessionID = sessionID
        self.order = order
        self.kind = kind
        self.plannedSeconds = plannedSeconds
        self.actualSeconds = actualSeconds
    }
}

/// Version 5 adds ``StepTime``.
public enum JournalSchemaV5: VersionedSchema {
    /// 5.0.0.
    public static let versionIdentifier = Schema.Version(5, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV4.models + [StepTime.self]
    }
}

extension Journal {
    /// Records the seconds spent in each step of `session`, in step order;
    /// a step never entered is recorded as 0. Replaces earlier records.
    public func recordStepTimes(
        _ seconds: [Double], of session: PracticeSession, for person: Person
    )
        throws
    {
        let id = session.id
        try context.delete(model: StepTime.self, where: #Predicate { $0.sessionID == id })
        for (step, spent) in zip(session.orderedSteps, seconds) {
            context.insert(
                StepTime(
                    personID: person.id, sessionID: id, order: step.order, kind: step.kind,
                    plannedSeconds: Double(step.plannedMinutes * 60), actualSeconds: spent))
        }
        try context.save()
    }

    /// `person`'s step times, oldest session first, in step order.
    public func stepTimes(for person: Person) throws -> [StepTime] {
        let id = person.id
        return try context.fetch(
            FetchDescriptor<StepTime>(
                predicate: #Predicate { $0.personID == id },
                sortBy: [SortDescriptor(\.sessionID), SortDescriptor(\.order)]))
    }

    /// Removes `person`'s step times, with the person.
    func removeStepTimes(of person: Person) throws {
        let id = person.id
        try context.delete(model: StepTime.self, where: #Predicate { $0.personID == id })
    }
}
