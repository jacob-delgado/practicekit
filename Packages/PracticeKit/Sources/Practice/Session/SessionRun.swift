import Foundation
import PracticeVocabulary

/// A session as it runs: which step is on, where its time has gone, each
/// step's coach, and whether it is running, paused, being stopped or over.
/// Every change takes the moment it happens, and one the state can't allow
/// throws, so an ended session can't change step and a paused one can't
/// count a rep.
public struct SessionRun: Equatable, Sendable {
    /// Why the session is paused.
    public enum Pause: Equatable, Sendable {
        /// The person paused it.
        case byPerson
        /// The Mac went to sleep; time asleep isn't practice.
        case macSlept
    }

    /// Practicing, or paused.
    public enum Underway: Equatable, Sendable {
        /// Practicing, the current step's time counting since this moment.
        case running(since: Date)
        /// Paused since this moment.
        case paused(since: Date, Pause)
    }

    /// How a session ended.
    public enum Ending: String, Equatable, Sendable {
        case finished, stopped, interrupted
    }

    /// Where the session is.
    public enum State: Equatable, Sendable {
        /// Running or paused.
        case underway(Underway)
        /// Stop was asked at this moment and awaits an answer; time stands
        /// still meanwhile.
        case askingToStop(Underway, askedAt: Date)
        /// Over.
        case ended(Ending, at: Date)
    }

    /// Why a change couldn't happen.
    public enum Failure: Error, Equatable {
        case notRunning, notPaused, notUnderway, notAskingToStop, ended, noSuchStep
        case notLastStep, noReps
        /// The review's run through is asking how it went: an answer, not
        /// a run.
        case asking
        /// The step on now has no run through to rate.
        case noRunThrough
        /// The run through isn't asking that now.
        case notAsked
        /// A review's run through, marked without saying what it played.
        case runThroughUnsaid
        /// The step on now works on what its plan says, not a part found
        /// or chosen for it.
        case takesNoPart
        /// What the step's run is played to counts in: none of the run
        /// can have been played yet.
        case countingIn
    }

    /// Whether what the step's run is played to, its song or the click,
    /// counts in as Clean or Miss is pressed: Play's or Record's bars
    /// before the song comes in, or the click's count-in (none, one or
    /// two bars, a lead-in's at least one) as the step's own start or a
    /// lead-in begins it. The app reads it (`SessionModel.stepCountIn`)
    /// from the step's player and click.
    public enum CountIn: Equatable, Sendable {
        /// Counting in: none of the run can have been played yet.
        case underWay
        /// Past its count-in, or none: the run can have been played.
        case notUnderWay
    }

    /// The steps, in order.
    public private(set) var steps: [PlannedStep]
    /// When it started.
    public let startedAt: Date
    /// Seconds in a planned minute: 60 (fewer under test).
    public let minuteLength: TimeInterval
    /// Where the session is.
    public private(set) var state: State
    /// The step on now.
    public private(set) var index = 0
    /// Each step's coach.
    public private(set) var coaches: [RepCoach]
    /// Each review step's run through, by step; nil for every other step.
    private var runThroughs: [RunThrough?]
    private var accrued: [TimeInterval]
    private var entered: Set<Int> = [0]
    private var chimed: Set<Int> = []
    private var pausedTotal: TimeInterval = 0

    /// A run of the approved `plan` from `date`, on its first step.
    public init(
        plan: ApprovedPlan, rules: PracticeRules = PracticeRules(), at date: Date,
        minuteLength: TimeInterval = 60
    ) {
        let steps = plan.steps
        self.steps = steps
        startedAt = date
        self.minuteLength = minuteLength
        state = .underway(.running(since: date))
        coaches = steps.map { RepCoach(for: $0.step, rules: rules) }
        runThroughs = steps.map { $0.step == .review ? RunThrough() : nil }
        accrued = Array(repeating: 0, count: steps.count)
    }

    // MARK: - Reading

    /// The step on now.
    public var step: PlannedStep { steps[index] }
    /// Its coach.
    public var coach: RepCoach { coaches[index] }
    /// Whether it is running now.
    public var isRunning: Bool {
        if case .underway(.running) = state { true } else { false }
    }
    /// Whether it is paused (and why), or nil.
    public var pause: Pause? {
        if case .underway(.paused(_, let why)) = state { why } else { nil }
    }
    /// Whether it has ended.
    public var isEnded: Bool {
        if case .ended = state { true } else { false }
    }
    /// Whether the step takes a rep now: running, on a step that counts
    /// them, whose coach takes more. Says nothing of a count-in, where a
    /// rep is still refused (``canRecordRep(countIn:)``).
    public var canRecordRep: Bool {
        isRunning && step.kind.countsReps && !coach.isDone && runThrough?.isAsking != true
    }
    /// Whether a rep marked now is counted, what the step's run is played
    /// to standing at `countIn`: as ``canRecordRep`` says, and not while
    /// it counts in.
    public func canRecordRep(countIn: CountIn) -> Bool {
        canRecordRep && countIn == .notUnderWay
    }
    /// The step on now's run through, when it is a review.
    public var runThrough: RunThrough? { runThroughs[index] }

    /// The step whose first run the session names: the one that played
    /// the day's cold run when it did, else the first that has a first run,
    /// but for a review, whose run is another song's or a test of its own.
    /// By place, not by order of steps: a person can skip ahead to a later
    /// song step for the cold run and come back to an earlier one warm.
    public var namedFirstRunStep: Int? {
        coaches.firstIndex { $0.coldRun != nil }
            ?? coaches.indices.first { steps[$0].step != .review && coaches[$0].firstRun != nil }
    }
    /// Whether there is a step before this one to go to.
    public var canGoBack: Bool { isUnderway && index > 0 }
    /// Whether there is a step after this one to go to.
    public var canGoForward: Bool { isUnderway && index < steps.count - 1 }
    /// Whether this is the last step, where the session finishes.
    public var isOnLastStep: Bool { index == steps.count - 1 }
    private var isUnderway: Bool {
        if case .underway = state { true } else { false }
    }

    /// Seconds practiced by `now`, leaving out pauses, the time Stop was
    /// being asked, and tuning, which isn't practice (``tuning(at:)``).
    public func elapsed(at now: Date) -> TimeInterval {
        max(0, standing(at: now).timeIntervalSince(startedAt) - pausedTotal - tuning(at: now))
    }

    /// Seconds spent in its Tune steps by `now`, pauses and the time Stop
    /// was being asked left out: the time its practice leaves out, live,
    /// where ``tuningSeconds`` is as of the last move.
    public func tuning(at now: Date) -> TimeInterval {
        steps.indices.filter { !steps[$0].kind.isTimed }
            .map { seconds(inStep: $0, at: now) }.reduce(0, +)
    }

    /// Whether the run, by `now`, has practiced less than the shortest
    /// session: a false start rather than one of the day's sittings.
    public func isFalseStart(at now: Date) -> Bool {
        elapsed(at: now) < Double(SessionPlan.shortest) * minuteLength
    }

    /// Seconds spent paused by `now`, the time Stop was asked included.
    public func paused(at now: Date) -> TimeInterval {
        if isEnded { return pausedTotal }
        return pausedTotal + Self.span(standing(at: now), now)
    }

    /// Seconds spent in step `step` by `now`.
    public func seconds(inStep step: Int, at now: Date) -> TimeInterval {
        guard accrued.indices.contains(step) else { return 0 }
        guard step == index, case .underway(.running(let since)) = state else {
            return accrued[step]
        }
        return accrued[step] + Self.span(since, now)
    }

    /// Seconds left in the step on now by `now`; negative once it's over;
    /// nil on Tune, which isn't timed.
    public func remaining(at now: Date) -> TimeInterval? {
        guard step.kind.isTimed else { return nil }
        return Double(step.minutes) * minuteLength - seconds(inStep: index, at: now)
    }

    /// Less time than this in a step is passing through it, not practicing
    /// it: five seconds of a real minute.
    private var passingThrough: TimeInterval { minuteLength / 12 }

    /// Each step's time once ended, for pacing: nil for a step never entered,
    /// the one cut short by a stop or an interruption, or Tune, which isn't
    /// timed.
    public var pacedSeconds: [Double?] {
        guard case .ended(let ending, _) = state else { return [] }
        return accrued.indices.map { step in
            // Only a step with time in it is paced: one passed through (two
            // quick presses of Next leave it a fraction of a second), or
            // visited only while paused, has none to judge.
            // Tune isn't timed, so has no pace.
            guard entered.contains(step), accrued[step] >= passingThrough,
                steps[step].kind.isTimed
            else { return nil }
            if step == index, ending != .finished { return nil }
            return accrued[step]
        }
    }

    /// Seconds spent in its Tune steps, pauses left out: by the last move
    /// to another step or pause while it runs, all of them once ended, a
    /// Tune step cut short by a stop or an interruption included, though
    /// it isn't paced. What the session's practiced time leaves out.
    public var tuningSeconds: TimeInterval {
        accrued.indices.filter { !steps[$0].kind.isTimed }.map { accrued[$0] }.reduce(0, +)
    }

    /// The moment time stands still at by `now`: now while running, else
    /// when it last stopped. A step changed while paused is journaled at
    /// this moment, so no later activity falls inside a pause.
    public func standing(at now: Date) -> Date {
        switch state {
        case .underway(.running): now
        case .underway(.paused(let since, _)): since
        case .askingToStop(.running, let askedAt): askedAt
        case .askingToStop(.paused(let since, _), _): since
        case .ended(_, let at): at
        }
    }

    // MARK: - Changing

    /// Pauses at `date`.
    public mutating func pause(_ why: Pause = .byPerson, at date: Date) throws(Failure) {
        guard case .underway(.running(let since)) = state else { throw .notRunning }
        accrued[index] += Self.span(since, date)
        state = .underway(.paused(since: date, why))
    }

    /// Resumes at `date`.
    public mutating func resume(at date: Date) throws(Failure) {
        guard case .underway(.paused(let since, _)) = state else { throw .notPaused }
        pausedTotal += Self.span(since, date)
        state = .underway(.running(since: date))
    }

    /// Goes to step `step` at `date`; the step left keeps its time, and its
    /// help and misses go with it.
    public mutating func go(to step: Int, at date: Date) throws(Failure) {
        guard case .underway(let underway) = state else {
            throw isEnded ? .ended : .notUnderway
        }
        guard steps.indices.contains(step) else { throw .noSuchStep }
        guard step != index else { return }
        coaches[index].leave()
        if case .running(let since) = underway {
            accrued[index] += Self.span(since, date)
            state = .underway(.running(since: date))
        }
        index = step
        entered.insert(step)
    }

    /// Counts a rep in the step on now, played over `played` of the song
    /// when it says. A review's run through, marked so, played
    /// `runningThrough`, which it must say. Refused while what the run is
    /// played to counts in (`countIn`, which every caller says, so no
    /// way of marking a run passes over it), as none of it can have been
    /// played: a pedal pressed early marks nothing.
    @discardableResult
    public mutating func record(
        _ rep: Rep, over played: PlayedStretch? = nil, runningThrough: RunThrough.Played? = nil,
        countIn: CountIn
    ) throws(Failure) -> RepCoach.Recorded {
        guard isRunning else { throw isEnded ? .ended : .notRunning }
        guard countIn == .notUnderWay else { throw .countingIn }
        if runThrough?.isAsking == true { throw .asking }
        if runThrough?.phase == .awaitingRun, runningThrough == nil { throw .runThroughUnsaid }
        guard step.kind.countsReps, let recorded = coaches[index].record(rep, over: played) else {
            throw .noReps
        }
        if recorded.wasColdRun { coldRunPlayedEarlier() }
        if recorded.run == .runThrough, let runningThrough {
            // Awaiting its run, as the coach was: it takes the mark.
            do { try runThroughs[index]?.mark(rep, over: runningThrough) } catch {
                throw .noReps
            }
        }
        return recorded
    }

    /// The review's missed run ended `miss`, kept going to the end or
    /// stopped (``RunThrough/answer(_:)``). Paused, as no run is marked,
    /// no answer is taken.
    public mutating func answerRunThrough(_ miss: RunThrough.Miss) throws(Failure) {
        guard isRunning else { throw isEnded ? .ended : .notRunning }
        guard runThroughs[index] != nil else { throw .noRunThrough }
        do { try runThroughs[index]?.answer(miss) } catch {
            throw .notAsked
        }
    }

    /// The review's run slipped in `part`, or nil when the person skips
    /// saying: rated.
    public mutating func runThroughSlipped(in part: SongFocus.Part?) throws(Failure) {
        guard isRunning else { throw isEnded ? .ended : .notRunning }
        guard runThroughs[index] != nil else { throw .noRunThrough }
        do { try runThroughs[index]?.slipped(in: part) } catch { throw .notAsked }
    }

    /// Asks to stop at `date`; time stands still until it's answered.
    public mutating func askToStop(at date: Date) throws(Failure) {
        guard case .underway(let underway) = state else {
            throw isEnded ? .ended : .notUnderway
        }
        if case .running(let since) = underway { accrued[index] += Self.span(since, date) }
        state = .askingToStop(underway, askedAt: date)
    }

    /// Keeps practicing at `date`, as it was before Stop was asked.
    public mutating func cancelStop(at date: Date) throws(Failure) {
        guard case .askingToStop(let underway, let askedAt) = state else {
            throw .notAskingToStop
        }
        switch underway {
        case .running:
            pausedTotal += Self.span(askedAt, date)
            state = .underway(.running(since: date))
        case .paused:
            state = .underway(underway)
        }
    }

    /// Stops, as of the moment Stop was asked.
    public mutating func stop() throws(Failure) {
        guard case .askingToStop(let underway, let askedAt) = state else {
            throw .notAskingToStop
        }
        end(underway, as: .stopped, at: askedAt)
    }

    /// Finishes at `date`, on the last step.
    public mutating func finish(at date: Date) throws(Failure) {
        guard case .underway(let underway) = state else {
            throw isEnded ? .ended : .notUnderway
        }
        guard isOnLastStep else { throw .notLastStep }
        if case .running(let since) = underway { accrued[index] += Self.span(since, date) }
        end(underway, as: .finished, at: date)
    }

    /// Ends because the app, the window or the person went away at `date`;
    /// while Stop was being asked, as of the asking.
    public mutating func interrupt(at date: Date) throws(Failure) {
        switch state {
        case .underway(let underway):
            if case .running(let since) = underway {
                accrued[index] += Self.span(since, date)
            }
            end(underway, as: .interrupted, at: date)
        case .askingToStop(let underway, let askedAt):
            end(underway, as: .interrupted, at: askedAt)
        case .ended:
            throw .ended
        }
    }

    /// Whether the step on now has just run out of time at `date` and not
    /// chimed yet; reading it changes nothing.
    public func isChimeDue(at date: Date) -> Bool {
        guard let remaining = remaining(at: date) else { return false }
        return isRunning && remaining <= 0 && !chimed.contains(index)
    }

    /// Advances to `date`: the step on now, once its time is up, for the
    /// chime; nil otherwise.
    public mutating func tick(at date: Date) -> Int? {
        guard isChimeDue(at: date) else { return nil }
        chimed.insert(index)
        return index
    }

    /// The seconds from `start` to `end`, never fewer than none: a moment
    /// given out of order adds nothing rather than taking time away.
    private static func span(_ start: Date, _ end: Date) -> TimeInterval {
        max(0, end.timeIntervalSince(start))
    }

    private mutating func end(_ underway: Underway, as ending: Ending, at date: Date) {
        if case .paused(let since, _) = underway {
            // Ended while paused: the pause counts as paused, and practice
            // ended where the pause began.
            pausedTotal += Self.span(since, date)
        }
        state = .ended(ending, at: date)
    }
}

/// What the step on now works on, and its coach.
extension SessionRun {
    /// The song plays over `now`, where it played over `earlier`: runs of
    /// the step on now over a plain loop saved as a section carry over to
    /// it (``RepCoach/carryRuns(from:to:)``). Returns how many.
    @discardableResult
    public mutating func carryRuns(from earlier: PlayedStretch, to now: PlayedStretch) -> Int {
        coaches[index].carryRuns(from: earlier, to: now)
    }

    /// Works on `focus` in the step on now, a long day's step on the part
    /// missed most, its song's: its runs pass on it from now on, counted
    /// afresh, the step's runs so far and a pass kept. Its focus already,
    /// nothing changes.
    public mutating func workOn(_ focus: SongFocus) throws(Failure) {
        guard case .underway = state else { throw isEnded ? .ended : .notUnderway }
        guard case .partMissedMost(let planned) = step.step, planned.song == focus.song else {
            throw .takesNoPart
        }
        guard planned != focus else { return }
        let focused = PracticeStep.partMissedMost(focus)
        steps[index] = PlannedStep(focused, minutes: step.minutes, id: step.id)
        coaches[index].refocus(on: focused)
    }

    /// The day's cold run of the session's song is played, earlier today
    /// or in this session: a later step on the song asks for a warm first
    /// run instead.
    public mutating func coldRunPlayedEarlier() {
        for step in coaches.indices { coaches[step].coldRunPlayedEarlier() }
    }

    /// The session's song plays at `fullSpeed` BPM, nil when that isn't
    /// known: the coaches' help slows it down by a share of it.
    public mutating func songPlays(atFullSpeed fullSpeed: Int?) {
        for step in coaches.indices { coaches[step].songFullSpeedBPM = fullSpeed }
    }

    /// Offers the step's coach's help for `reason`.
    public mutating func askForHelp(_ reason: HelpReason) throws(Failure) {
        guard !isEnded else { throw .ended }
        coaches[index].ask(reason)
    }

    /// The person is trying `suggestion`.
    public mutating func take(_ suggestion: Suggestion) throws {
        guard !isEnded else { throw Failure.ended }
        try coaches[index].take(suggestion)
    }

    /// Puts the step's help away.
    public mutating func dismissHelp() {
        coaches[index].dismissHelp()
    }
}
