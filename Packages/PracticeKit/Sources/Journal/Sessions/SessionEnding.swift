import Foundation
import PracticeVocabulary
import SwiftData

extension PracticeSession {
    /// How a session ended: played to its last step, stopped early by the
    /// person, or cut short by the app closing, the window closing or the
    /// person being removed. What was practiced counts either way.
    public enum Ending: String, Sendable, CaseIterable {
        case finished, stopped, interrupted
    }
}

/// How one session ended, kept beside it (sessions from before version 13
/// have none, and read as finished).
@Model
public final class SessionEnding {
    /// The identity.
    public var id = UUID()
    /// The session: a ``PracticeSession/id``.
    public var sessionID = UUID()
    /// Whose session: a ``Person/id``.
    public var personID = UUID()
    /// The ending's raw value.
    public var reasonValue = PracticeSession.Ending.finished.rawValue
    /// When it ended.
    public var at = Date.now

    /// How it ended.
    public var reason: PracticeSession.Ending {
        PracticeSession.Ending(rawValue: reasonValue) ?? .finished
    }

    /// `sessionID` ended as `reason` at `date`.
    public init(sessionID: UUID, personID: UUID, reason: PracticeSession.Ending, at date: Date) {
        self.sessionID = sessionID
        self.personID = personID
        reasonValue = reason.rawValue
        at = date
    }
}

/// What one step of a session was, in words: "F major, position 3",
/// "Song A, Chorus", "G to D". Kept beside the step, which holds only its
/// kind.
@Model
public final class StepDetail {
    /// The identity.
    public var id = UUID()
    /// The session: a ``PracticeSession/id``.
    public var sessionID = UUID()
    /// Whose session: a ``Person/id``.
    public var personID = UUID()
    /// The step's place in the session, from 0.
    public var order = 0
    /// What the step was, as shown.
    public var title = ""
    /// What it worked on, by identity (a scale's or a chord change's id),
    /// read according to the step's kind.
    public var item: String?

    /// Step `order` of `sessionID` was `title`.
    public init(sessionID: UUID, personID: UUID, order: Int, title: String, item: String?) {
        self.sessionID = sessionID
        self.personID = personID
        self.order = order
        self.title = title
        self.item = item
    }
}

/// Version 13 adds ``SessionEnding`` and ``StepDetail``.
public enum JournalSchemaV13: VersionedSchema {
    /// 13.0.0.
    public static let versionIdentifier = Schema.Version(13, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV12.models + [SessionEnding.self, StepDetail.self]
    }
}

extension SessionStep {
    /// A step as planned: its kind, minutes, and what it is in words when
    /// that's more than its kind.
    public struct Plan: Equatable, Sendable {
        /// What the step is for.
        public var kind: StepKind
        /// Minutes planned.
        public var minutes: Int
        /// What it is, as shown ("F major, position 3"); nil when the kind
        /// says it all.
        public var title: String?
        /// What it works on; nil for a step on no one item.
        public var item: PracticeItem?

        /// A step of `kind` for `minutes`.
        public init(
            kind: StepKind, minutes: Int, title: String? = nil, item: PracticeItem? = nil
        ) {
            self.kind = kind
            self.minutes = minutes
            self.title = title
            self.item = item
        }
    }
}

extension Journal {
    /// Starts a session for `person` with its planned steps, and what each
    /// is when it has a title, in one save.
    public func startSession(
        for person: Person, plannedMinutes: Int, songPath: String?, steps: [SessionStep.Plan],
        at date: Date
    ) throws -> PracticeSession {
        return try write {
            let session = PracticeSession(
                person: person, plannedMinutes: plannedMinutes, songPath: songPath, startedAt: date)
            context.insert(session)
            session.steps = steps.enumerated().map { order, step in
                SessionStep(order: order, kind: step.kind.rawValue, plannedMinutes: step.minutes)
            }
            for (order, step) in steps.enumerated() {
                guard let title = step.title else { continue }
                context.insert(
                    StepDetail(
                        sessionID: session.id, personID: person.id, order: order, title: title,
                        item: step.item?.stepItem(for: step.kind)))
            }
            return session
        }
    }

    /// Ends `session` as `ending` at `date`, in one save: its end, the
    /// seconds it spent paused, how it ended, and each step's time where it
    /// is known (nil for a step never entered or cut short, which isn't
    /// paced). An empty list leaves any step times already kept.
    public func end(
        _ session: PracticeSession, as ending: PracticeSession.Ending, at date: Date,
        pausedSeconds: Double, stepSeconds: [Double?]
    ) throws {
        try write {
            session.endedAt = date
            session.pausedSeconds = pausedSeconds
            let id = session.id
            guard let person = session.person else { return }
            try context.delete(model: SessionEnding.self, where: #Predicate { $0.sessionID == id })
            context.insert(
                SessionEnding(sessionID: id, personID: person.id, reason: ending, at: date))
            if !stepSeconds.isEmpty {
                try context.delete(model: StepTime.self, where: #Predicate { $0.sessionID == id })
            }
            for (step, spent) in zip(session.orderedSteps, stepSeconds) {
                guard let spent else { continue }
                context.insert(
                    StepTime(
                        personID: person.id, sessionID: id, order: step.order, kind: step.kind,
                        plannedSeconds: Double(step.plannedMinutes * 60), actualSeconds: spent))
            }
        }
    }

    /// How each of `sessions` ended, by session; one with no record (from
    /// before version 13) finished.
    public func endings(of sessions: [PracticeSession]) throws -> [UUID: PracticeSession.Ending] {
        let ids = Set(sessions.map(\.id))
        let known = try context.fetch(FetchDescriptor<SessionEnding>())
            .filter { ids.contains($0.sessionID) }
        let byID = Dictionary(known.map { ($0.sessionID, $0.reason) }, uniquingKeysWith: { $1 })
        return Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, byID[$0.id] ?? .finished) })
    }

    /// What each step of `session` was, by its order, where it has a title.
    public func details(of session: PracticeSession) throws -> [Int: StepDetail] {
        let id = session.id
        let details = try context.fetch(
            FetchDescriptor<StepDetail>(predicate: #Predicate { $0.sessionID == id }))
        return Dictionary(details.map { ($0.order, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Keeps that step `order` of `session` worked on `title` (`item`)
    /// after all: a scale changed in its step. Once the step has
    /// runs, they stay what they were played on: the step becomes "F
    /// major, position 3, then D Dorian, position 1", on no one item. Kept
    /// by the session's person, as its other details are.
    public func change(
        stepAt order: Int, of session: PracticeSession, to title: String, item: PracticeItem?
    ) throws {
        try write {
            let steps = session.orderedSteps
            let step = steps.indices.contains(order) ? steps[order] : nil
            let kept = step.flatMap { StepKind(rawValue: $0.kind) }.flatMap {
                item?.stepItem(for: $0)
            }
            let hasRuns = !(step?.orderedReps.isEmpty ?? true)
            if let detail = try details(of: session)[order] {
                if hasRuns, detail.title != title {
                    detail.title = "\(detail.title), then \(title)"
                    detail.item = nil
                } else {
                    detail.title = title
                    detail.item = kept
                }
            } else if let personID = session.person?.id {
                context.insert(
                    StepDetail(
                        sessionID: session.id, personID: personID, order: order, title: title,
                        item: hasRuns ? nil : kept))
            }
        }
    }

    /// Ends every session started before `cutoff` that never ended (the app
    /// quit or crashed mid-session) as interrupted, at the last moment it
    /// shows activity: a step entered or left, a rep, or its start. What
    /// was practiced counts; no step is paced. Returns how many it ended.
    @discardableResult
    public func endUnfinishedSessions(startedBefore cutoff: Date) throws -> Int {
        return try write {
            let open = try context.fetch(
                FetchDescriptor<PracticeSession>(
                    predicate: #Predicate { $0.endedAt == nil && $0.startedAt < cutoff }))
            for session in open {
                let steps = session.orderedSteps
                let times =
                    [session.startedAt] + steps.compactMap(\.startedAt)
                    + steps.compactMap(\.endedAt)
                    + steps.flatMap(\.orderedReps).map(\.playedAt)
                let last = times.max() ?? session.startedAt
                session.endedAt = last
                if let person = session.person {
                    context.insert(
                        SessionEnding(
                            sessionID: session.id, personID: person.id, reason: .interrupted,
                            at: last))
                }
            }
            return open.count
        }
    }

    /// Removes `person`'s endings and step details, with the person.
    func removeEndingsAndDetails(of person: Person) throws {
        let id = person.id
        try context.delete(model: SessionEnding.self, where: #Predicate { $0.personID == id })
        try context.delete(model: StepDetail.self, where: #Predicate { $0.personID == id })
    }
}
