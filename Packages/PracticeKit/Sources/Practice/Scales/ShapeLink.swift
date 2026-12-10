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

/// The pentatonic box a major or natural minor position is built on, and
/// the two notes it adds there.
public struct PentatonicBox: Equatable, Sendable {
    /// The pentatonic in the same numbered position.
    public let step: ScaleStep
    /// The notes added, as the scale writes them, in scale order.
    public let added: [String]
    /// How many frets up from the box the position sits: 12 where, at the
    /// nut, the position is played an octave up and the box isn't.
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

    /// The pentatonic box this major or natural minor numbered position is
    /// built on: A natural minor's position 1 is A minor pentatonic's box
    /// 1 with B and F. Nil for any other scale, whose shape is said
    /// otherwise, and for the open position.
    public var pentatonicBox: PentatonicBox? {
        let type: ScaleType? =
            switch scale.type {
            case .major: .majorPentatonic
            case .naturalMinor: .minorPentatonic
            default: nil
            }
        guard case .number = position, let type else { return nil }
        let pentatonic = Scale(key: scale.key, type: type)
        let places = Set(
            Fretboard.notes(of: scale, in: position).inPosition.map { [$0.string, $0.fret] })
        let box = Fretboard.notes(of: pentatonic, in: position).inPosition
        guard
            let frets = [0, 12, -12].first(where: { frets in
                box.allSatisfy { places.contains([$0.string, $0.fret + frets]) }
            })
        else { return nil }
        let added = zip(scale.pitchClasses, scale.notes).filter { !pentatonic.contains($0.0) }
        return PentatonicBox(
            step: ScaleStep(pentatonic, position), added: added.map(\.1), frets: frets)
    }
}
