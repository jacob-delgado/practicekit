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

    /// What a session's run measured by its end: the seconds it spent
    /// paused and tuning, and each step's time for pacing.
    public struct Measured: Equatable, Sendable {
        /// Seconds paused.
        public var pausedSeconds: Double
        /// Seconds in its Tune steps, pauses left out, which its practiced
        /// time leaves out.
        public var tuningSeconds: Double
        /// Each step's time, by its order, for pacing: nil for a step never
        /// entered or cut short, which isn't paced; empty to pace none.
        public var stepSeconds: [Double?]

        /// `pausedSeconds` paused, `tuningSeconds` tuning, and each step's
        /// `stepSeconds`.
        public init(pausedSeconds: Double, tuningSeconds: Double, stepSeconds: [Double?]) {
            self.pausedSeconds = pausedSeconds
            self.tuningSeconds = tuningSeconds
            self.stepSeconds = stepSeconds
        }
    }
}

extension SongTimeChange {
    /// `session`'s end, practice on its song; nil for a session on none.
    init?(endOf session: PracticeSession) {
        guard let song = session.songID else { return nil }
        self.init(person: session.person.id, song: song, change: .practiced)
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
        /// What it works on: a part of the session's song or a song, a
        /// scale or a chord change; nil for a step on no one item. A song
        /// is kept only for a review, which plays its own; another step on
        /// a song plays its session's.
        public var item: PracticeItem?
        /// The warm-up's exercise, by its id in Practice's catalog.
        public var exerciseID: String?

        /// `step` for `minutes`, on `item`, or the warm-up exercise
        /// `exerciseID`.
        public init(
            step: MethodStep, minutes: Int, item: PracticeItem? = nil, exerciseID: String? = nil
        ) {
            self.step = step
            self.minutes = minutes
            self.item = item
            self.exerciseID = exerciseID
        }
    }
}

extension Journal {
    /// Starts a session for `person` on `song` with its planned steps, in
    /// one save, on the day of `date` in `calendar`'s time zone. It is
    /// planned for their minutes. A part not of `song` is refused
    /// (``Failure/sectionUnknown``).
    public func startSession(
        for person: Person, song: SongID?, steps: [SessionStep.Plan], at date: Date,
        calendar: Calendar = .current
    ) throws -> PracticeSession {
        return try write {
            let session = PracticeSession(
                person: person, song: try song.map(record(of:)), startedAt: date, in: calendar)
            context.insert(session)
            for (order, plan) in steps.enumerated() {
                let step = SessionStep(
                    session: session, order: order, step: plan.step, plannedMinutes: plan.minutes)
                context.insert(step)
                try keep(plan.item, in: step)
                if plan.step == .warmUp { step.itemID = plan.exerciseID }
            }
            return session
        }
    }

    /// Keeps `item` as what `step` works on: a part of the session's song
    /// by its record, a scale or a change by its identity, and a review's
    /// song. Another step's song is its session's.
    private func keep(_ item: PracticeItem?, in step: SessionStep) throws {
        step.itemSection = nil
        step.itemID = nil
        step.reviewedSong = nil
        switch (step.kind, item) {
        case (.review, .song(let song)):
            step.reviewedSong = try record(of: song)
        case (.hearIt, .section(let id)), (.song, .section(let id)),
            (.eyesClosed, .section(let id)):
            guard let part = try sectionRecord(id, of: step.session.song) else {
                throw Failure.sectionUnknown
            }
            step.itemSection = part
        case (.scale, .scale(let id)), (.chordChanges, .change(let id)):
            step.itemID = id
        default:
            break
        }
    }

    /// Ends `session` as `ending` at `date`, in one save: its end, how it
    /// ended, and what its run `measured`, the seconds it spent paused and
    /// tuning and each step's time where it is known. A session ends once:
    /// ended again, it throws ``Failure/sessionEnded`` and stays as it
    /// ended. Its day's summaries are folded afresh in the same save, and
    /// its whole reviews counted on in each song's progress.
    /// Once kept, tells of the time it added to its song
    /// (``songTimeChanged``).
    public func end(
        _ session: PracticeSession, as ending: PracticeSession.Ending, at date: Date,
        measured: PracticeSession.Measured
    ) throws {
        try write {
            guard session.endedAt == nil else { throw Failure.sessionEnded }
            session.endedAt = date
            session.endingValue = ending.rawValue
            session.pausedSeconds = measured.pausedSeconds
            session.tuningSeconds = measured.tuningSeconds
            let paced = measured.stepSeconds
            if !paced.isEmpty {
                for step in session.orderedSteps {
                    step.actualSeconds =
                        paced.indices.contains(step.order) ? paced[step.order] : nil
                }
            }
            try rederive(session.person, on: [session.day])
            try countReviews(endedWith: session)
        }
        tellOf(SongTimeChange(endOf: session).map { [$0] } ?? [])
    }

    /// Keeps that step `order` of `session` works on `item` after all: a
    /// scale changed in its step. Once the step has runs, they stay what
    /// they were played on, so the step is left on no one item. A step of
    /// a session that has ended folds its day's summaries afresh, and a
    /// review moved off a song or onto one counts both songs' whole
    /// reviews afresh.
    public func change(
        stepAt order: Int, of session: PracticeSession, to item: PracticeItem?
    ) throws {
        try write {
            guard let step = session.orderedSteps.first(where: { $0.order == order }) else {
                return
            }
            let reviewed = step.reviewedSong
            try keep(step.orderedReps.isEmpty ? item : nil, in: step)
            try rederiveIfEnded(session)
            guard session.endedAt != nil, step.reviewedSong != reviewed else { return }
            for song in [reviewed, step.reviewedSong].compactMap(\.self) {
                try refreshReviewFacts(of: song, for: session.person)
            }
        }
    }

    /// Ends every session started before `cutoff` that never ended (the app
    /// quit or crashed mid-session) as interrupted, at the last moment it
    /// shows activity: a step entered or left, a rep, or its start. What
    /// was practiced counts, its tuning the span of its Tune steps
    /// (``PracticeSession/tuningSeconds``); no step is paced. They end
    /// oldest first, by their starts, as sessions ended one at a time
    /// would, each day's summaries folded afresh and its whole reviews
    /// counted on as each ends. Returns how
    /// many it ended, once kept telling of the time each added to its
    /// song, in that order (``songTimeChanged``).
    @discardableResult
    public func endUnfinishedSessions(startedBefore cutoff: Date) throws -> Int {
        let ended = try write {
            let open = try context.fetch(
                FetchDescriptor<PracticeSession>(
                    predicate: #Predicate { $0.endedAt == nil && $0.startedAt < cutoff },
                    sortBy: [SortDescriptor(\.startedAt)]))
            for session in open {
                let steps = session.orderedSteps
                let times =
                    [session.startedAt] + steps.compactMap(\.startedAt)
                    + steps.compactMap(\.endedAt)
                    + steps.flatMap(\.orderedReps).map(\.playedAt)
                let last = times.max() ?? session.startedAt
                session.endedAt = last
                session.endingValue = PracticeSession.Ending.interrupted.rawValue
                session.tuningSeconds = session.tuningByItsSteps(
                    endingAt: last, pausedSeconds: session.pausedSeconds)
                try rederive(session.person, on: [session.day])
                try countReviews(endedWith: session)
            }
            return open
        }
        tellOf(ended.compactMap(SongTimeChange.init(endOf:)))
        return ended.count
    }
}
