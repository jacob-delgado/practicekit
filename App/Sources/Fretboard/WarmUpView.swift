import Practice
import SwiftUI
import Theory

/// The warm-up step's main view: today's exercise on the fretboard, what to
/// do, and the least-pressure check it ends with.
struct WarmUpView: View {
    let exercise: WarmUp

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.title).pageTitleStyle()
                    Text(exercise.pace)
                }
                if !exercise.notes.isEmpty {
                    FretboardView(
                        notes: exercise.notes, summary: summary,
                        lifted: Set(exercise.lifted.map { ["\($0.string)-\($0.fret)"] } ?? []),
                        showsKey: true)
                }
                // Numbered in text, not circled: under the board's numbered
                // finger dots, a circled 1 reads as finger 1.
                ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(index + 1).").monospacedDigit()
                        Text(step).fixedSize(horizontal: false, vertical: true)
                    }
                    // Read as one: "1. Put all four fingers down…".
                    .accessibilityElement(children: .combine)
                }
                GroupBox {
                    Label(WarmUp.pressureCheck, systemImage: "hand.raised")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(24)
            .frame(maxWidth: 720, alignment: .leading)
        }
    }

    /// The fretboard in words, for VoiceOver.
    private var summary: String {
        let frets = exercise.notes.map(\.fret)
        let strings = Set(exercise.notes.map(\.string))
        let range = "\(frets.min() ?? 0) to \(frets.max() ?? 0)"
        let lifting =
            exercise.lifted?.finger.map { ", finger \($0) ringed: it lifts, then goes back down" }
            ?? ""
        return strings.count == 1
            ? "Fretboard: fingers 1 to 4 on frets \(range) of the G string\(lifting)"
            : "Fretboard: one finger per fret, frets \(range), on all six strings"
    }
}

/// The warm-up step's main view as a session shows it, beside its steps.
@MainActor
private func warmUpPreview(_ exercise: WarmUp) -> some View {
    WarmUpView(exercise: exercise)
        .frame(width: 700, height: 640)
}

#Preview("Spider") {
    warmUpPreview(.spider)
}

#Preview("Finger order 1-3-2-4") {
    warmUpPreview(.fingerOrder([1, 3, 2, 4]))
}

#Preview("Finger order 1-3-2-4, dark") {
    warmUpPreview(.fingerOrder([1, 3, 2, 4]))
        .preferredColorScheme(.dark)
}

#Preview("Independence, lifting finger 2") {
    warmUpPreview(.independence(lifting: 2))
}

#Preview("Loosening: no fretboard") {
    warmUpPreview(.loosening)
}
