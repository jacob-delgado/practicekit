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

    /// Whether a session runs, or how and when it ended.
    public enum State: Equatable, Sendable {
        case running
        case ended(Ending, at: Date)
    }
}

extension SessionStep {
    /// A step as planned: the step of the method, its minutes, and what
    /// it works on.
    public struct Plan: Equatable, Sendable {
        /// The step of the method.
        public var step: MethodStep
        /// Minutes planned.
        public var minutes: Int
        /// What it works on: a part or a song, a scale or a chord change;
        /// nil for a step on no one item. A song is kept only for a
        /// review, which plays its own; another step on a song plays its
        /// session's.
        public var item: PracticeItem?
        /// The name of the part `item` names: "Chorus".
        public var sectionName: String?
        /// The warm-up's exercise, by its id in Practice's catalog.
        public var exerciseID: String?

        /// `step` for `minutes`, on `item` (the part called
        /// `sectionName`), or the warm-up exercise `exerciseID`.
        public init(
            step: MethodStep, minutes: Int, item: PracticeItem? = nil,
            sectionName: String? = nil, exerciseID: String? = nil
        ) {
            self.step = step
            self.minutes = minutes
            self.item = item
            self.sectionName = sectionName
            self.exerciseID = exerciseID
        }
    }
}

extension Journal {
    /// Starts a session for `person` on `song` with its planned steps, in
    /// one save. It is planned for their minutes.
    public func startSession(
        for person: Person, song: SongID?, steps: [SessionStep.Plan], at date: Date
    ) throws -> PracticeSession {
        return try write {
            let session = PracticeSession(
                person: person, song: try song.map(record(of:)), startedAt: date)
            context.insert(session)
            for (order, plan) in steps.enumerated() {
                let step = SessionStep(
                    session: session, order: order, step: plan.step, plannedMinutes: plan.minutes)
                context.insert(step)
                try keep(plan.item, sectionName: plan.sectionName, in: step)
                if plan.step == .warmUp { step.itemID = plan.exerciseID }
            }
            return session
        }
    }

    /// Keeps `item` as what `step` works on, the part being called
    /// `sectionName`: a part, a scale or a change by its identity, and a
    /// review's song. Another step's song is its session's.
    private func keep(_ item: PracticeItem?, sectionName: String?, in step: SessionStep) throws {
        step.itemSectionID = nil
        step.itemSectionName = nil
        step.itemID = nil
        step.reviewedSong = nil
        switch (step.kind, item) {
        case (.review, .song(let song)):
            step.reviewedSong = try record(of: song)
        case (.hearIt, .section(let id)), (.song, .section(let id)),
            (.eyesClosed, .section(let id)):
            step.itemSectionID = id
            step.itemSectionName = sectionName
        case (.scale, .scale(let id)), (.chordChanges, .change(let id)):
            step.itemID = id
        default:
            break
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
            session.endingValue = ending.rawValue
            session.pausedSeconds = pausedSeconds
            guard !stepSeconds.isEmpty else { return }
            for step in session.orderedSteps {
                step.actualSeconds =
                    stepSeconds.indices.contains(step.order) ? stepSeconds[step.order] : nil
            }
        }
    }

    /// Keeps that step `order` of `session` works on `item` (the part
    /// called `sectionName`) after all: a scale changed in its step. Once
    /// the step has runs, they stay what they were played on, so the step
    /// is left on no one item.
    public func change(
        stepAt order: Int, of session: PracticeSession, to item: PracticeItem?,
        sectionName: String? = nil
    ) throws {
        try write {
            guard let step = session.orderedSteps.first(where: { $0.order == order }) else {
                return
            }
            try keep(
                step.orderedReps.isEmpty ? item : nil, sectionName: sectionName, in: step)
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
                session.endingValue = PracticeSession.Ending.interrupted.rawValue
            }
            return open.count
        }
    }
}
