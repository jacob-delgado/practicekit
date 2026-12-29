import Foundation
import PracticeVocabulary
import Theory

extension TheoryLesson {
    /// What the modes build on, said as advice: the Keys lessons and the
    /// scales on the path each mode changes a note of, each named once,
    /// as all of them or as what's done and what's still to do. Nil once
    /// all are done. The modes stay open either way, and it says so, as
    /// "best after" alone read as a lock.
    public static func modesAdvice(done: Set<String>, passedScales: Set<String>) -> String? {
        let keysDone = keys.allSatisfy { done.contains($0.id) }
        let foundations = ScalePath.modesFoundations
        let scalesDone = foundations.filter { passedScales.contains($0.id) }
        // Not "open now", beside scales named for their open position.
        let open = " You can start the modes now; this is only advice."
        guard keysDone || !scalesDone.isEmpty else {
            return "Best after \(listing(withKeys: true, scales: foundations))." + open
        }
        guard let left = stillToDo(done: done, passedScales: passedScales) else { return nil }
        let doneNow =
            scalesDone.count == foundations.count
            ? "the \(foundations.count.spelledOut) scales"
            : listing(withKeys: keysDone, scales: scalesDone)
        return
            "Best after the Keys lessons and \(foundations.count.spelledOut) scales. Done: \(doneNow). Still to do: \(left)."
            + open
    }

    /// Over the Which Mode deck, whose cards ask what the Modes lessons
    /// teach: advice to do them first, never a lock. Nil once every Modes
    /// lesson in `done` is done.
    public static func whichModeAdvice(done: Set<String>) -> String? {
        // A lesson's ID is the same on every home.
        let modesDone = modes(home: PitchClass(0)).allSatisfy { done.contains($0.id) }
        return modesDone
            ? nil
            : "Best after the Modes lessons. You can answer these now; this is only advice."
    }

    /// The advice where room is short, as in Choose Scale: only what is
    /// still to do. Nil once all are done.
    public static func modesStillToDo(done: Set<String>, passedScales: Set<String>) -> String? {
        stillToDo(done: done, passedScales: passedScales).map { "Modes are best after: \($0)." }
    }

    /// "the Keys lessons, G major (open position) and A natural minor
    /// (position 1)"; nil when none is left.
    private static func stillToDo(done: Set<String>, passedScales: Set<String>) -> String? {
        let keysLeft = keys.contains { !done.contains($0.id) }
        let scalesLeft = ScalePath.modesFoundations.filter { !passedScales.contains($0.id) }
        guard keysLeft || !scalesLeft.isEmpty else { return nil }
        return listing(withKeys: keysLeft, scales: scalesLeft)
    }

    private static func listing(withKeys: Bool, scales: [ScaleStep]) -> String {
        let names =
            (withKeys ? ["the Keys lessons"] : [])
            + scales.map(\.titleInASentence)
        guard let last = names.last, names.count > 1 else { return names.joined() }
        return names.dropLast().joined(separator: ", ") + " and \(last)"
    }
}

extension ScalePath {
    /// What the modes grow from: position 1 of A minor and G major
    /// pentatonic, the boxes most players learn first, then the major or
    /// natural minor each of the path's modes changes a note of, in the
    /// path's order (G major for G Mixolydian, C major for C Lydian).
    public static let modesFoundations: [ScaleStep] = {
        let boxes = [
            ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1)),
            ScaleStep(Scale(key: PitchClass(7), type: .majorPentatonic), .number(1)),
        ]
        let parents = Set(beginner.compactMap(parent(of:)))
        return boxes + beginner.filter(parents.contains)
    }()

    /// The major or natural minor `step`'s mode changes a note of, in its
    /// shape; nil for a step that isn't a mode.
    private static func parent(of step: ScaleStep) -> ScaleStep? {
        guard
            let mode = Mode.allCases.first(where: {
                $0.isDrilled && $0.scaleType == step.scale.type
            })
        else { return nil }
        let type: ScaleType = mode.isMajor ? .major : .naturalMinor
        return ScaleStep(Scale(key: step.scale.key, type: type), step.position)
    }
}
