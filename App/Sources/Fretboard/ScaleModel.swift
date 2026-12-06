import Foundation
import Journal
import Observation
import Practice
import Theory

/// The scale step: the person's current scale on the path and its gate, or
/// on day 7 a passed scale to review; or a scale they chose, with its gate
/// until it is passed and a review after.
@MainActor
@Observable
final class ScaleModel {
    /// What the step shows. One value, so a review never shows a gate and a
    /// finished path never shows a scale.
    enum Mode: Equatable {
        /// Working through `step`'s gate, with these parts passed.
        case learning(ScaleStep, passed: Set<GatePart>)
        /// Just passed every part of `step`.
        case passed(ScaleStep, next: ScaleStep?)
        /// Day 7: a minute on a scale already passed.
        case review(ScaleStep, done: Bool)
        /// Every scale on the path is passed and none is due for review.
        case pathDone
        /// The person's scale progress couldn't be read; says so.
        case failed(String)
    }

    private(set) var mode = Mode.pathDone
    private(set) var problem: String?
    private let journal: Journal
    private let person: Person

    init(journal: Journal, person: Person, choice: Drill.ScaleChoice, on date: Date = .now) {
        self.journal = journal
        self.person = person
        load(choice, on: date)
    }

    /// The scale shown, if any.
    var step: ScaleStep? {
        switch mode {
        case .learning(let step, _), .passed(let step, _), .review(let step, _): step
        case .pathDone, .failed: nil
        }
    }

    /// Records that `part` of the current scale's gate was passed.
    func pass(_ part: GatePart, at date: Date = .now) {
        guard case .learning(let step, var passed) = mode else { return }
        do {
            let progress = try journal.pass(
                part.rawValue, of: step.id, allParts: Set(step.gate.map(\.rawValue)), for: person,
                at: date)
            passed.insert(part)
            if progress.passedAt != nil {
                let all = Set(
                    try journal.scaleProgress(for: person).filter { $0.value.passedAt != nil }.keys)
                mode = .passed(step, next: ScalePath.current(passed: all))
            } else {
                mode = .learning(step, passed: passed)
            }
        } catch {
            problem = "That could not be saved. Try again."
        }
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
                mode = .learning(step, passed: Set(parts))
            }
            return
        }
        let passed = progress.filter { $0.value.passedAt != nil }
        let lastSeen = passed.compactMapValues { $0.reviewedAt ?? $0.passedAt }
        switch ScalePath.forDay(lastSeen: lastSeen, on: date) {
        case .review(let step):
            mode = .review(step, done: false)
        case .learn(let step):
            let parts = progress[step.id]?.partsPassed.compactMap(GatePart.init) ?? []
            mode = .learning(step, passed: Set(parts))
        case nil:
            mode = .pathDone
        }
    }
}
