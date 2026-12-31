import Foundation
import Journal
import Library
import Observation
import Practice
import Theory

/// The scale step: the person's current scale on the path and its gate, or
/// on the review day a passed scale to review; or a scale they chose, with
/// its gate until it is passed and a review after. A passed scale due to
/// be played from memory comes first, once (docs/design.md, *Guided step
/// views*). The coach passes the gate part by part (5 clean in a row at the
/// part's tempo); a person who knows the scale already can mark it passed,
/// and undo that.
@MainActor
@Observable
final class ScaleModel {
    /// What the step shows. One value, so a review never shows a gate and a
    /// finished path never shows a scale.
    /// A scale marked known: the parts it had passed before, and when.
    struct Known: Equatable {
        let partsBefore: Set<GatePart>
        let at: Date
    }

    indirect enum Mode: Equatable {
        /// A passed scale, `step`, due to be played once from memory
        /// before the step's own work, `then`.
        case checking(ScaleStep, then: Mode)
        /// Working through `step`'s gate.
        case learning(ScaleStep, gate: GateCoach)
        /// Just passed every part of `step`; `known` holds what Undo puts
        /// back when the person marked it known, and is nil when the coach
        /// passed it.
        case passed(ScaleStep, next: ScaleStep?, known: Known?)
        /// A minute on a scale already passed: the review day's, or one
        /// the person chose or asked to review now. Its first run, from
        /// memory, is `coldRun` once judged.
        case review(ScaleStep, minute: ReviewMinute, coldRun: Rep?)
        /// Every scale on the path is passed and none is due for review;
        /// `review` is the one played longest ago, to review now.
        case pathDone(review: ScaleStep?)
        /// The person's scale progress couldn't be read; says so.
        case failed(String)
    }

    /// What the step's work on its scale is for.
    enum Job: Equatable {
        /// The scale's own work: its gate, its review, the path.
        case work
        /// A long day's last stretch: the scale worked on earlier, played
        /// once from memory, then as phrases. Its run from memory is the
        /// session's alone, never its gate's or its review's.
        case recall
    }

    /// How a run from memory went, for the step to say.
    enum ColdRunResult: Equatable {
        /// Clean: it stays passed.
        case clean(ScaleStep)
        /// Missed: played from memory again on `again`, when another miss
        /// would put it back on the path if `nextMissSlips`.
        case missed(ScaleStep, again: Date, nextMissSlips: Bool)
        /// Missed once too often in a row: back on the path, its first
        /// part to pass again.
        case slipped(ScaleStep)
        /// Recalled at a long day's end, as `rep` says.
        case recalled(ScaleStep, Rep)
    }

    private(set) var mode = Mode.pathDone(review: nil) {
        didSet {
            heldRun = nil
            if Self.clickTempo(in: mode) != Self.clickTempo(in: oldValue) { clickTempoChanged() }
            // Edit's Undo and Redo of I Know This One were for the scale
            // shown before: on another they would do nothing.
            if Self.step(of: mode) != Self.step(of: oldValue) { undo.withdraw() }
        }
    }
    /// Told as the click's tempo (``clickTempo``) changes with the mode,
    /// however it changed: a part passed, by a run or the ear check, a
    /// review begun, the scale known, or another scale chosen.
    @ObservationIgnored var clickTempoChanged: () -> Void = {}
    /// How the last run from memory went: the check's, or the review's.
    private(set) var coldRunResult: ColdRunResult?
    /// Why the last run, clean but slower than its part's tempo, held the
    /// count instead of adding to it; nil after any other run.
    private(set) var heldRun: String?
    private(set) var problem: String?
    /// The next day the step reviews a passed scale instead of the next to
    /// learn: the same day of the week every week.
    let reviewDay: Date
    /// The method's numbers, for the days a passed scale comes back.
    let rules: PracticeRules
    let job: Job
    private let journal: Journal
    private let person: Person
    /// The person's scales' runs from memory and passes, as last read.
    private var histories: [ScaleHistory] = []
    /// When each of the person's gate parts passed, as last read.
    private var partPasses: [PartPassed] = []
    /// What the modes build on that is still to do, said in Choose Scale
    /// when a mode is chosen; nil once all are done.
    private(set) var modesStillToDo: String?
    /// Edit › Undo I Know This One, offered while the step's view shows
    /// (`ScaleView`).
    @ObservationIgnored let undo = UndoOffers()

    init(
        journal: Journal, person: Person, choice: Drill.ScaleChoice,
        rules: PracticeRules = PracticeRules(), on date: Date = .now
    ) {
        self.journal = journal
        self.person = person
        self.rules = rules
        job = .work
        reviewDay = ScalePath.nextReviewDay(from: date)
        load(choice, on: date)
    }

    /// `step`, recalled at a long day's end: once from memory, then a
    /// minute of phrases.
    init(
        journal: Journal, person: Person, recalling step: ScaleStep,
        rules: PracticeRules = PracticeRules(), on date: Date = .now
    ) {
        self.journal = journal
        self.person = person
        self.rules = rules
        job = .recall
        reviewDay = ScalePath.nextReviewDay(from: date)
        do {
            histories = try journal.scaleFacts(for: person, rules: rules).histories
        } catch {
            mode = .failed("Your scale progress couldn't be read.")
            return
        }
        mode = .review(step, minute: .ready, coldRun: nil)
    }

    /// Seconds in the review's minute: 60, or under UI test 2, so a test
    /// sees it end, or as many as `PRACTICEKIT_UI_TEST_DRILL_MINUTE` says,
    /// so a test can act while one runs, as the chord drill's does.
    static var reviewSeconds: Double {
        #if DEBUG
            if let seconds = ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_DRILL_MINUTE"]
                .flatMap(Double.init)
            {
                return seconds
            }
            if UITestLibrary.isActive { return 2 }
        #endif
        return 60
    }

    /// The scale the step works on, if any; while a check comes first,
    /// the one after it.
    var step: ScaleStep? { Self.step(of: mode) }
    /// The scale of the session's song's confirmed key, for the step to
    /// say whether it is that; nil without a song or a confirmed key. Read
    /// with ``readSongScale(of:)``, or set by a preview.
    var songScale: SongScale?

    private static func step(of mode: Mode) -> ScaleStep? {
        switch mode {
        case .checking(_, let then): step(of: then)
        case .learning(let step, _), .passed(let step, _, _), .review(let step, _, _): step
        case .pathDone, .failed: nil
        }
    }

    /// The passed scale to play once from memory before the step's own
    /// work, while it is due.
    var check: ScaleStep? {
        if case .checking(let step, _) = mode { step } else { nil }
    }

    /// Whether one more miss from memory puts `step` back on the path to
    /// learn again: its last runs from memory since it passed missed.
    func nextMissSlips(_ step: ScaleStep) -> Bool {
        guard job == .work else { return false }
        return histories.first { $0.scaleID == step.id }?.slipsWithAMiss(rules: rules) == true
    }

    /// The path's stretch around the scale being learned, as the person
    /// stands on it: none for a scale off the path, or past learning.
    var pathStretch: ScalePath.Stretch? {
        guard case .learning(let step, _) = mode else { return nil }
        return ScalePath.stretch(around: step, histories: histories)
    }

    /// Each passed scale's id with the day it passed, so a how-to names
    /// a shape the person knows.
    var passedOn: [String: Date] { ScaleHistory.passedDays(in: histories) }

    /// The day each passed part of the gate being played passed.
    var partsPassedOn: [GatePart: Date] {
        guard case .learning(let step, let gate) = mode else { return [:] }
        let dated = partPasses.compactMap { pass -> (GatePart, Date)? in
            guard pass.scaleID == step.id, let part = GatePart(rawValue: pass.part),
                gate.passed.contains(part)
            else { return nil }
            return (part, pass.at)
        }
        return Dictionary(dated, uniquingKeysWith: max)
    }

    /// The part of the gate being played; none in a review or once passed.
    var partBeingPlayed: GatePart? {
        if case .learning(_, let gate) = mode { gate.current } else { nil }
    }

    /// The click's tempo: the part being played's, if it has one; from
    /// memory, the tempo the scale passed at.
    var clickTempo: Int? { Self.clickTempo(in: mode) }

    /// The click's tempo in `mode`.
    private static func clickTempo(in mode: Mode) -> Int? {
        switch mode {
        case .checking(let step, _), .review(let step, _, _): step.reviewPart.tempoBPM
        case .learning(_, let gate): gate.current?.tempoBPM
        case .passed, .pathDone, .failed: nil
        }
    }

    /// Whether the next Clean or Miss judges a run from memory: the
    /// check's, or the review's first.
    var awaitsColdRun: Bool {
        switch mode {
        case .checking, .review(_, _, nil): true
        default: false
        }
    }

    /// Whether the step shows the scale's neck, sound and how-to: not
    /// while it is to be played from memory.
    var showsTheScale: Bool { !awaitsColdRun }

    /// Counts a run of the part being played, at `tempoBPM` (nil with the
    /// click off); the coach's fifth clean in a row passes it. Says what
    /// the run did, for VoiceOver, as the page shows it after
    /// (``GateCoach/markSaid(_:atBPM:)``): the count, why a slower run
    /// held it, or the part passed and what comes next; why a pass
    /// couldn't be saved. Nil outside the gate, or with only the ear
    /// check left, which grades itself.
    @discardableResult
    func record(_ rep: Rep, tempoBPM: Int?, at date: Date = .now) -> String? {
        guard case .learning(let step, var gate) = mode else { return nil }
        let before = gate
        let counted = gate.record(rep, tempoBPM: tempoBPM)
        let said = counted.map { gate.markSaid($0, atBPM: tempoBPM) }
        if case .passed(let part) = counted {
            save([part], of: step, gate: gate, otherwise: before, at: date)
            return problem
                ?? [said, afterAPartSaid(step)].compactMap(\.self).joined(separator: " ")
        }
        mode = .learning(step, gate: gate)
        if case .held = counted { heldRun = said }
        return said
    }

    /// Records that `part` of the current scale's gate was passed: the ear
    /// check, which grades itself.
    func pass(_ part: GatePart, at date: Date = .now) {
        guard case .learning(let step, let gate) = mode else { return }
        save(
            [part], of: step,
            gate: GateCoach(gate: step.gate, passed: gate.passed.union([part])),
            otherwise: gate, at: date)
    }

    /// Marks the whole scale passed: the person can play it already.
    func know(at date: Date = .now) {
        guard case .learning(let step, let gate) = mode else { return }
        let rest = step.gate.filter { !gate.passed.contains($0) }
        save(
            rest, of: step, gate: GateCoach(gate: step.gate, passed: Set(step.gate)),
            otherwise: gate, known: Known(partsBefore: gate.passed, at: date), at: date)
    }

    /// Undoes marking the scale known: back to the parts it had passed.
    func undoKnown() {
        guard case .passed(let step, _, let known?) = mode else { return }
        do {
            #if DEBUG
                try UITestJournal.refuseScaleUndoIfAsked()
            #endif
            try journal.unpass(
                step.id, keeping: step.gate.filter(known.partsBefore.contains).map(\.rawValue),
                markedKnownAt: known.at, for: person)
            problem = nil
            mode = .learning(
                step, gate: GateCoach(gate: step.gate, passed: known.partsBefore))
        } catch {
            problem = "That could not be undone. Try again."
        }
    }

    /// Saves `parts` of `step` passed: on to the passed scale once its gate
    /// is, else `gate`; `otherwise` stays when it can't be saved. `known`
    /// marks a scale the person said they know, with what it had before.
    private func save(
        _ parts: [GatePart], of step: ScaleStep, gate: GateCoach, otherwise: GateCoach,
        known: Known? = nil, at date: Date
    ) {
        do {
            for part in parts {
                try journal.pass(
                    part.rawValue, of: step.id, allParts: Set(step.gate.map(\.rawValue)),
                    for: person, at: date)
            }
            partPasses = try journal.gatePartPasses(for: person)
            problem = nil
            guard gate.isPassed else {
                mode = .learning(step, gate: gate)
                return
            }
            // Read again, so what's passed shows at once: the song's
            // scale in a shape just passed, as Choose Scale offers it.
            histories = try journal.scaleFacts(for: person, rules: rules).histories
            mode = .passed(step, next: ScalePath.nextToLearn(histories), known: known)
        } catch {
            mode = .learning(step, gate: otherwise)
            problem = "That could not be saved. Try again."
        }
    }

    /// Whether Choose Scale is open, from the step's button or the
    /// Session menu.
    var isChoosing = false

    /// Whether another scale can be chosen now: not while a scale is
    /// played from memory, which choosing would skip.
    var canChoose: Bool { job == .work && check == nil && showsTheScale }

    /// Works on `choice` instead, from its start: what the person chose in
    /// the step.
    func choose(_ choice: Drill.ScaleChoice, on date: Date = .now) {
        coldRunResult = nil
        problem = nil
        load(choice, on: date)
    }

    /// The path's button in Choose Scale, naming what choosing it plays
    /// today: "Next on Your Path (G major, open position)".
    func pathTitle(on date: Date = .now) -> String {
        ScalePath.nextTitle(ScalePath.forDay(histories, on: date, rules: rules)?.step)
    }

    /// Once every scale on the path is passed, reviews the one played
    /// longest ago now rather than waiting for the review day.
    func reviewNow() {
        guard case .pathDone(let step?) = mode else { return }
        mode = .review(step, minute: .ready, coldRun: nil)
    }

    private func load(_ choice: Drill.ScaleChoice, on date: Date) {
        let progress: [String: ScaleFacts]
        do {
            progress = try journal.scaleFacts(for: person, rules: rules)
            histories = progress.histories
            partPasses = try journal.gatePartPasses(for: person)
            modesStillToDo = TheoryLesson.modesStillToDo(
                done: try journal.theoryLessonsDone(for: person), passedScales: progress.passed)
        } catch {
            mode = .failed("Your scale progress couldn't be read.")
            return
        }
        func learning(_ step: ScaleStep) -> Mode {
            self.learning(step, partsPassed: progress[step.id]?.partsPassed ?? [])
        }
        switch (choice, ScalePath.forDay(histories, on: date, rules: rules)) {
        case (.chosen(let step), _):
            // A scale already passed is a minute's review; else its gate.
            mode =
                progress[step.id]?.passedAt != nil
                ? .review(step, minute: .ready, coldRun: nil) : learning(step)
        case (.nextOnPath, .review(let step)):
            mode = .review(step, minute: .ready, coldRun: nil)
        case (.nextOnPath, .learn(let step)):
            mode = learning(step)
        case (.nextOnPath, nil):
            mode = .pathDone(review: ScalePath.seenLongestAgo(histories, on: date, rules: rules))
        }
        // A review's own first run is from memory: no check of it first.
        guard let check = ScalePath.check(histories, on: date, rules: rules) else { return }
        if case .review(let step, _, _) = mode, step == check { return }
        mode = .checking(check, then: mode)
    }

    /// `step`'s gate, with `partsPassed` passed.
    private func learning(_ step: ScaleStep, partsPassed: Set<String>) -> Mode {
        let parts = partsPassed.compactMap(GatePart.init)
        return .learning(step, gate: GateCoach(gate: step.gate, passed: Set(parts)))
    }
}

/// The scale of the session's song's key, offered beside the step.
extension ScaleModel {
    /// Reads the scale of `song`'s confirmed key again, at the Key the
    /// person plays it at.
    func readSongScale(of song: Song?) {
        guard let song else {
            songScale = nil
            return
        }
        do {
            let shift = try journal.songSettings(of: song.id, for: person).keyShift
            songScale = SongScale(of: song, at: shift, passed: Set(passedOn.keys))
        } catch {
            // Only offered beside the step: a Key that can't be read
            // offers none, rather than the scale at another Key, and the
            // song's own screen says what couldn't be read.
            songScale = nil
        }
    }
}

/// What a run on the gate says to VoiceOver as it passes a part.
extension ScaleModel {
    /// What comes after a part of `step` passed, said: the scale passed,
    /// or the part now played, as its row reads.
    fileprivate func afterAPartSaid(_ step: ScaleStep) -> String? {
        switch mode {
        case .passed: "You passed \(step.title)."
        case .learning(_, let gate): gate.current.map { "Now: \(step.describe($0))." }
        default: nil
        }
    }
}

/// Runs from memory: the check before the step's work, and the review's
/// first run, then its minute.
extension ScaleModel {
    /// What the next Clean or Miss does, for the session's coach: judge
    /// the run from memory awaited; nothing, in the review's minute or a
    /// recall's phrases after it, played freely; else count the run.
    var coachAwaits: CoachStage.ScaleAwaits {
        switch mode {
        case .checking, .review(_, _, nil): .runFromMemory
        case .review: .freePlay
        case .learning, .passed, .pathDone, .failed: .runsInARow
        }
    }

    /// Judges the run from memory awaited: the check's, which then gives
    /// way to the step's work, or the review's first. How it went; nil
    /// when none was awaited, or it couldn't be saved (``problem``).
    @discardableResult
    func recordColdRun(_ rep: Rep, at date: Date = .now) -> ColdRunResult? {
        if case .checking(let check, let then) = mode {
            guard let result = saveColdRun(rep, of: check, at: date) else { return nil }
            mode = then
            coldRunResult = result
            relearnIfSlipped(result)
            return result
        }
        guard case .review(let step, let minute, nil) = mode else { return nil }
        if job == .recall {
            mode = .review(step, minute: minute, coldRun: rep)
            coldRunResult = .recalled(step, rep)
            return coldRunResult
        }
        guard let result = saveColdRun(rep, of: step, at: date) else { return nil }
        mode = .review(step, minute: minute, coldRun: rep)
        coldRunResult = result
        relearnIfSlipped(result)
        return result
    }

    /// A scale that slipped is learned again before anything else: the
    /// step goes to its gate, from the part it passes again.
    private func relearnIfSlipped(_ result: ColdRunResult) {
        guard case .slipped(let step) = result else { return }
        do {
            mode = learning(
                step,
                partsPassed: try journal.scaleFacts(for: person, rules: rules)[step.id]?.partsPassed
                    ?? [])
        } catch {
            mode = .failed("Your scale progress couldn't be read.")
        }
    }

    /// Saves `rep` as a run of `step` from memory: a miss that makes too
    /// many in a row takes it off passed. Nil, saying so, when it can't be
    /// saved.
    private func saveColdRun(_ rep: Rep, of step: ScaleStep, at date: Date) -> ColdRunResult? {
        do {
            let history = try journal.scaleFacts(for: person, rules: rules).histories
                .first { $0.scaleID == step.id }
            if rep == .miss, history?.slipsWithAMiss(rules: rules) == true {
                try journal.recordSlip(
                    of: step.id, relearning: step.reviewPart.rawValue, for: person, at: date)
                problem = nil
                return .slipped(step)
            }
            try journal.recordColdRun(of: step.id, clean: rep == .clean, for: person, at: date)
            problem = nil
            histories = try journal.scaleFacts(for: person, rules: rules).histories
            guard rep == .miss else { return .clean(step) }
            let calendar = Calendar.current
            let again = calendar.date(
                byAdding: .day, value: rules.daysToCheckAgainAfterMiss,
                to: calendar.startOfDay(for: date))
            return .missed(step, again: again ?? date, nextMissSlips: nextMissSlips(step))
        } catch {
            problem = "That could not be saved. Try again."
            return nil
        }
    }

    /// Starts the review's minute at `date`, after `countIn` seconds of
    /// count-in.
    func startReview(at date: Date = .now, countIn: TimeInterval = 0) {
        changeMinute { (minute: inout ReviewMinute) throws(ReviewMinute.Failure) in
            try minute.start(at: date, seconds: Self.reviewSeconds, countIn: countIn)
        }
    }

    /// Ends the review's minute under way with nothing counted, so Start
    /// begins it again.
    func stopReview() {
        changeMinute { (minute: inout ReviewMinute) throws(ReviewMinute.Failure) in
            try minute.stop()
        }
    }

    /// Starts the review's minute over at `date`, counted in again.
    func restartReview(at date: Date = .now, countIn: TimeInterval = 0) {
        changeMinute { (minute: inout ReviewMinute) throws(ReviewMinute.Failure) in
            try minute.stop()
            try minute.start(at: date, seconds: Self.reviewSeconds, countIn: countIn)
        }
    }

    /// Whether the review's minute is counting in.
    var isCountingIn: Bool {
        if case .review(_, .countingIn, _) = mode { true } else { false }
    }

    /// Moves the review's minute on: its count-in over, or its time up.
    func tick(_ date: Date = .now) {
        guard case .review(let step, var minute, let coldRun) = mode else { return }
        let before = minute
        _ = minute.tick(at: date)
        // Only a change redraws the step, not every tick.
        if minute != before { mode = .review(step, minute: minute, coldRun: coldRun) }
    }

    /// Holds a running minute while the session is paused.
    func hold(at date: Date = .now) {
        changeMinute { (minute: inout ReviewMinute) throws(ReviewMinute.Failure) in
            try minute.hold(at: date)
        }
    }

    /// Runs a held minute on when the session resumes.
    func resume(at date: Date = .now) {
        changeMinute { (minute: inout ReviewMinute) throws(ReviewMinute.Failure) in
            try minute.resume(at: date)
        }
    }

    /// Changes the review's minute; nothing in another mode, or for a
    /// change its minute isn't in a state for.
    private func changeMinute(
        _ change: (inout ReviewMinute) throws(ReviewMinute.Failure) -> Void
    ) {
        guard case .review(let step, var minute, let coldRun) = mode else { return }
        do {
            try change(&minute)
        } catch {
            return Self.nothingToDo(error)
        }
        mode = .review(step, minute: minute, coldRun: coldRun)
    }

    /// What a minute's change it isn't in a state for needs: nothing, as
    /// a pause before the minute starts, or a resume after it ends.
    private static func nothingToDo(_ error: ReviewMinute.Failure) {
        switch error {
        case .notReady, .notRunning, .notHeld: break
        }
    }
}
