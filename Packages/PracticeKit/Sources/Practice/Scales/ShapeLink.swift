import Foundation
import Theory

/// A scale passed before whose shape a step plays, string for string.
public struct ShapeLink: Equatable, Sendable {
    /// The scale passed.
    public let passed: ScaleStep
    /// The day it passed.
    public let passedOn: Date
    /// How many frets up from it the step sits: down when negative, and
    /// on the same frets with another home at 0.
    public let frets: Int
}

extension ScaleStep {
    /// Of the scales passed, each id with its day, the first passed whose
    /// shape this step plays, never the step itself: G major pentatonic's
    /// position 1 is A minor pentatonic's box 2 five frets lower.
    public func sameShape(amongPassed passed: [String: Date]) -> ShapeLink? {
        passed.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.lazy
            .compactMap { id, day -> ShapeLink? in
                guard id != self.id, let known = ScaleStep(id: id),
                    let frets = Fretboard.shift(
                        from: known.scale, in: known.position, to: scale, in: position)
                else { return nil }
                return ShapeLink(passed: known, passedOn: day, frets: frets)
            }
            .first
    }

    /// A mode's home major or minor in the same position, the shape it
    /// plays with a note changed; nil for a scale that is no mode.
    public var yardstick: ScaleStep? {
        scale.type.mode?.yardstick.scaleType.map {
            ScaleStep(Scale(key: scale.key, type: $0), position)
        }
    }
}
