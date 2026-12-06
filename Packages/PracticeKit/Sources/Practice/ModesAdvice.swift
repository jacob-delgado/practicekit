import Theory

extension TheoryLesson {
    /// What the Modes lessons build on that is still to do, said as advice:
    /// the Keys lessons, and position 1 of A minor and G major pentatonic on
    /// the scale path. Nil once all are done. The lessons stay open either
    /// way.
    public static func modesAdvice(done: Set<String>, passedScales: Set<String>) -> String? {
        let keysLeft = keys.contains { !done.contains($0.id) }
        let positionsLeft = ScalePath.pentatonicFirstPositions
            .filter { !passedScales.contains($0.id) }
            .map { "\($0.scale.name) \($0.position.name)" }
        let left = (keysLeft ? ["the Keys lessons"] : []) + positionsLeft
        guard let last = left.last else { return nil }
        let list = left.count > 1 ? left.dropLast().joined(separator: ", ") + " and \(last)" : last
        return
            "Best after the Keys lessons and position 1 of both pentatonic scales. Still to do: \(list)."
    }
}

extension ScalePath {
    /// Position 1 of A minor and G major pentatonic: the boxes most players
    /// learn first, which the modes grow from.
    public static let pentatonicFirstPositions = [
        ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1)),
        ScaleStep(Scale(key: PitchClass(7), type: .majorPentatonic), .number(1)),
    ]
}
