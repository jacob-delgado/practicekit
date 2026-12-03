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
                    Text(exercise.title).font(.largeTitle.bold())
                    Text("Not a speed test: \(WarmUp.tempoBPM) BPM, even and relaxed.")
                        .foregroundStyle(.secondary)
                }
                if !exercise.notes.isEmpty {
                    FretboardView(notes: exercise.notes, summary: summary)
                }
                ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { index, step in
                    Label {
                        Text(step)
                    } icon: {
                        Image(systemName: "\(index + 1).circle")
                    }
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
        return strings.count == 1
            ? "Fretboard: fingers 1 to 4 on frets \(range) of the G string"
            : "Fretboard: one finger per fret, frets \(range), on all six strings"
    }
}

#Preview {
    WarmUpView(exercise: .fingerOrder([1, 3, 2, 4]))
}
