import Practice
import SwiftUI
import Theory

/// The scale step's main view: the scale on a 15-fret neck with the notes
/// outside its position faded, and the gate to pass (or, on day 7, a
/// minute's review).
struct ScaleView: View {
    @Bindable var model: ScaleModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let step = model.step {
                    header(step)
                    board(step)
                }
                content
                if let problem = model.problem {
                    Text(problem).foregroundStyle(.red)
                }
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
        }
    }

    private func header(_ step: ScaleStep) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(step.scale.name.capitalizedFirst).font(.pageTitle)
            Text(
                "\(step.position.name.capitalizedFirst). Not tied to the song's key. Roots are orange."
            )
            .foregroundStyle(.secondary)
        }
    }

    private func board(_ step: ScaleStep) -> some View {
        let notes = Fretboard.notes(of: step.scale, in: step.position)
        let highest = max(Fretboard.lastFret, notes.inPosition.map(\.fret).max() ?? 0)
        let frets = notes.inPosition.map(\.fret)
        return FretboardView(
            notes: notes.inPosition, faded: notes.outside, frets: 0...highest,
            summary:
                "Fretboard: \(step.title), frets \(frets.min() ?? 0) to \(frets.max() ?? 0); the rest of the scale faded"
        )
    }

    @ViewBuilder
    private var content: some View {
        switch model.mode {
        case .learning(_, let passed):
            Text("The gate: pass all three to move on.").font(.headline)
            ForEach(GatePart.allCases, id: \.self) { part in
                GateRow(part: part, isPassed: passed.contains(part)) { model.pass(part) }
            }
        case .passed(let step, let next):
            Label("You passed \(step.title).", systemImage: "checkmark.seal.fill")
                .font(.headline).foregroundStyle(.green)
            Text(
                next.map { "Next time: \($0.title). This one comes back for review on day 7." }
                    ?? "That was the last scale on the path. Each one comes back for review on day 7."
            )
        case .review(_, let done):
            Text("Review: play it up and down for one minute, relaxed and even.").font(.headline)
            Button(done ? "Reviewed" : "Mark Reviewed") { model.reviewed() }
                .disabled(done)
        case .pathDone:
            Text("Every scale on the path is passed.").font(.pageTitle)
            Text("Each one comes back for a minute's review on day 7 of the week.")
                .foregroundStyle(.secondary)
        case .failed(let sentence):
            Text(sentence).foregroundStyle(.red)
            Text("Go on to the next step, or stop the session.").foregroundStyle(.secondary)
        }
    }
}

/// One part of the gate: what to play, and marking it passed.
private struct GateRow: View {
    let part: GatePart
    let isPassed: Bool
    let pass: () -> Void

    var body: some View {
        HStack {
            Image(systemName: isPassed ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isPassed ? .green : .secondary)
                .accessibilityHidden(true)
            Text(part.title)
            Spacer()
            Button(isPassed ? "Passed" : "Mark Passed", action: pass)
                .disabled(isPassed)
                .accessibilityLabel(
                    isPassed ? "Passed: \(part.title)" : "Mark passed: \(part.title)")
        }
    }
}

extension String {
    /// The string with its first letter capitalized: "open position" → "Open position".
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
