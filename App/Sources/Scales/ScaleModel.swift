import Foundation
import Journal
import Observation
import Practice
import Theory

/// The scale step: the person's current scale on the path and its gate, or
/// on the review day a passed scale to review; or a scale they chose, with
/// its gate until it is passed and a review after. The coach passes the gate part
/// by part (5 clean in a row at the part's tempo); a person who knows the
/// scale already can mark it passed, and undo that.
@MainActor
@Observable
final class ScaleModel {
    /// What the step shows. One value, so a review never shows a gate and a
    /// finished path never shows a scale.
    enum Mode: Equatable {
        /// Working through `step`'s gate.
        case learning(ScaleStep, gate: GateCoach)
        /// Just passed every part of `step`; `known` holds the parts passed
        /// before the person marked it known, for Undo, and is nil when
        /// the coach passed it.
        case passed(ScaleStep, next: ScaleStep?, known: Set<GatePart>?)
        /// A minute on a scale already passed: the review day's, or one
        /// the person chose or asked to review now.
        case review(ScaleStep, done: Bool)
        /// Every scale on the path is passed and none is due for review;
        /// `review` is the one played longest ago, to review now.
        case pathDone(review: ScaleStep?)
        /// The person's scale progress couldn't be read; says so.
        case failed(String)
    }

    private(set) var mode = Mode.pathDone(review: nil)
    private(set) var problem: String?
    /// The next day the step reviews a passed scale instead of the next to
    /// learn: the same day of the week every week.
    let reviewDay: Date
    private let journal: Journal
    private let person: Person
    private let rules: PracticeRules

    init(
        journal: Journal, person: Person, choice: Drill.ScaleChoice,
        rules: PracticeRules = PracticeRules(), on date: Date = .now
    ) {
        self.journal = journal
        self.person = person
        self.rules = rules
        reviewDay = ScalePath.nextReviewDay(from: date)
        #if DEBUG
            do {
                try UITestScales.passEveryOneIfAsked(in: journal, for: person, on: date)
            } catch {
                problem = "The test's passed scales couldn't be saved."
            }
        #endif
        load(choice, on: date)
    }

    /// The scale shown, if any.
    var step: ScaleStep? {
        switch mode {
        case .learning(let step, _), .passed(let step, _, _), .review(let step, _): step
        case .pathDone, .failed: nil
        }
    }

    /// The part of the gate being played; none in a review or once passed.
    var partBeingPlayed: GatePart? {
        if case .learning(_, let gate) = mode { gate.current } else { nil }
    }

    /// The click's tempo for the part being played, if it has one.
    var clickTempo: Int? { partBeingPlayed?.tempoBPM }

    /// Counts a run of the part being played, at `tempoBPM` (nil with the
    /// click off); the coach's fifth clean in a row passes it.
    func record(_ rep: Rep, tempoBPM: Int?, at date: Date = .now) {
        guard case .learning(let step, var gate) = mode else { return }
        let before = gate
        guard let part = gate.record(rep, tempoBPM: tempoBPM) else {
            mode = .learning(step, gate: gate)
            return
        }
        save([part], of: step, gate: gate, otherwise: before, at: date)
    }

    /// Records that `part` of the current scale's gate was passed: the ear
    /// check, which grades itself.
    func pass(_ part: GatePart, at date: Date = .now) {
        guard case .learning(let step, let gate) = mode else { return }
        save(
            [part], of: step,
            gate: GateCoach(gate: step.gate, passed: gate.passed.union([part]), rules: rules),
            otherwise: gate, at: date)
    }

    /// Marks the whole scale passed: the person can play it already.
    func know(at date: Date = .now) {
        guard case .learning(let step, let gate) = mode else { return }
        let rest = step.gate.filter { !gate.passed.contains($0) }
        save(
            rest, of: step, gate: GateCoach(gate: step.gate, passed: Set(step.gate), rules: rules),
            otherwise: gate, known: gate.passed, at: date)
    }

    /// Undoes marking the scale known: back to the parts it had passed.
    func undoKnown() {
        guard case .passed(let step, _, let known?) = mode else { return }
        do {
            try journal.unpass(
                step.id, keeping: step.gate.filter(known.contains).map(\.rawValue), for: person)
            mode = .learning(step, gate: GateCoach(gate: step.gate, passed: known, rules: rules))
        } catch {
            problem = "That could not be undone. Try again."
        }
    }

    /// Saves `parts` of `step` passed: on to the passed scale once its gate
    /// is, else `gate`; `otherwise` stays when it can't be saved. `known`
    /// marks a scale the person said they know, with what it had before.
    private func save(
        _ parts: [GatePart], of step: ScaleStep, gate: GateCoach, otherwise: GateCoach,
        known: Set<GatePart>? = nil, at date: Date
    ) {
        do {
            for part in parts {
                try journal.pass(
                    part.rawValue, of: step.id, allParts: Set(step.gate.map(\.rawValue)),
                    for: person, at: date)
            }
            problem = nil
            guard gate.isPassed else {
                mode = .learning(step, gate: gate)
                return
            }
            let all = Set(
                try journal.scaleProgress(for: person).filter { $0.value.passedAt != nil }.keys)
            mode = .passed(step, next: ScalePath.current(passed: all), known: known)
        } catch {
            mode = .learning(step, gate: otherwise)
            problem = "That could not be saved. Try again."
        }
    }

    /// Once every scale on the path is passed, reviews the one played
    /// longest ago now rather than waiting for the review day.
    func reviewNow() {
        guard case .pathDone(let step?) = mode else { return }
        mode = .review(step, done: false)
    }

    /// Records that the review scale was played.
    func reviewed(at date: Date = .now) {
        guard case .review(let step, false) = mode else { return }
        do {
            try journal.review(step.id, for: person, at: date)
            mode = .review(step, done: true)
        } catch {
            problem = "That could not be saved. Try again."
        }
    }

    private func load(_ choice: Drill.ScaleChoice, on date: Date) {
        let progress: [String: ScaleProgress]
        do {
            progress = try journal.scaleProgress(for: person)
        } catch {
            mode = .failed("Your scale progress couldn't be read.")
            return
        }
        if case .chosen(let step) = choice {
            // A scale already passed is a minute's review; else its gate.
            if progress[step.id]?.passedAt != nil {
                mode = .review(step, done: false)
            } else {
                let parts = progress[step.id]?.partsPassed.compactMap(GatePart.init) ?? []
                mode = .learning(
                    step, gate: GateCoach(gate: step.gate, passed: Set(parts), rules: rules))
            }
            return
        }
        let histories: [ScaleHistory]
        do {
            histories = try journal.scaleHistories(for: person)
        } catch {
            mode = .failed("Your scale progress couldn't be read.")
            return
        }
        switch ScalePath.forDay(histories, on: date, rules: rules) {
        case .review(let step):
            mode = .review(step, done: false)
        case .learn(let step):
            let parts = progress[step.id]?.partsPassed.compactMap(GatePart.init) ?? []
            mode = .learning(
                step, gate: GateCoach(gate: step.gate, passed: Set(parts), rules: rules))
        case nil:
            mode = .pathDone(
                review: ScalePath.seenLongestAgo(histories, on: date, rules: rules))
        }
    }
}
