import Practice
import SwiftUI
import Theory

/// How to play the scale step's shape, in words: a mode as its home's
/// major or minor with a note changed, then where the hand starts, where
/// it moves and where it stretches.
struct HowToPlay: View {
    let step: ScaleStep
    /// The part of the gate being played, which the click line follows.
    var part: GatePart?
    /// The scales passed, each id with its day, so a shape already known
    /// is named as the person's own.
    var passed: [String: Date] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How to play it").font(.headline)
            HowToPlayLines(step: step, part: part, passed: passed)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How to play it")
    }
}

/// How to play it, folded away under its title: in a review, where the
/// scale is passed already and the minute is the work, so the first time's
/// instructions don't read as the review's.
struct FoldedHowToPlay: View {
    let step: ScaleStep
    @State private var isExpanded = false

    var body: some View {
        Disclosure(isExpanded: $isExpanded) {
            HowToPlayLines(step: step).padding(.top, 6)
        } label: {
            Text("How to play it").font(.headline)
        }
    }
}

/// The how-to's lines, under its title.
private struct HowToPlayLines: View {
    let step: ScaleStep
    var part: GatePart?
    var passed: [String: Date] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(ScaleHowTo(step: step, part: part, passed: passed).lines, id: \.self) {
                Text($0).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// How to play `scale` in `position`, at the scale step's width.
@MainActor
private func howToPlayPreview(
    _ scale: Scale, _ position: ScalePosition, part: GatePart? = nil
) -> some View {
    let step = ScaleStep(scale, position)
    return HowToPlay(step: step, part: part ?? step.gate.first)
        .frame(width: 600, alignment: .leading)
        .padding()
}

#Preview("G Mixolydian, open position") {
    howToPlayPreview(Scale(key: PitchClass(7), type: .mixolydian), .open)
}

#Preview("G Mixolydian, position 1") {
    howToPlayPreview(Scale(key: PitchClass(7), type: .mixolydian), .number(1))
}

#Preview("G major pentatonic, position 1: box 2 passed") {
    HowToPlay(
        step: ScaleStep(Scale(key: PitchClass(7), type: .majorPentatonic), .number(1)),
        passed: ["9-minorPentatonic-1": .now, "9-minorPentatonic-2": .now]
    )
    .frame(width: 600, alignment: .leading)
    .padding()
}

#Preview("A Dorian, position 1: A natural minor passed") {
    HowToPlay(
        step: ScaleStep(Scale(key: PitchClass(9), type: .dorian), .number(1)),
        passed: ["9-naturalMinor-1": .now.addingTimeInterval(-86_400 * 20)]
    )
    .frame(width: 600, alignment: .leading)
    .padding()
}

#Preview("A natural minor, position 1: a reach back") {
    howToPlayPreview(Scale(key: PitchClass(9), type: .naturalMinor), .number(1))
}

#Preview("A minor pentatonic, box 1: not a mode") {
    howToPlayPreview(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))
}

#Preview("A minor pentatonic, two notes a click") {
    howToPlayPreview(
        Scale(key: PitchClass(9), type: .minorPentatonic), .number(1), part: .twoNotesPerClick)
}

#Preview("E♭ Lydian, position 1, chosen in Theory and Cards") {
    howToPlayPreview(Scale(key: PitchClass(3), type: .lydian), .number(1))
}

#Preview("Folded away, in a review") {
    FoldedHowToPlay(step: ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1)))
        .frame(width: 600, alignment: .leading)
        .padding()
}
