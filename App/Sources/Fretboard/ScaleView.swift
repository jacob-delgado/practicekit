import Practice
import SwiftUI
import Theory

/// The scale step's main view: the scale on a 15-fret neck with the notes
/// outside its position faded, and the gate to pass (or, on day 7, a
/// minute's review).
struct ScaleView: View {
    @Bindable var model: ScaleModel
    /// What the dots say: which finger, which note, or which degree.
    @State private var show = DotLabel.fingers

    enum DotLabel: String, CaseIterable, Identifiable {
        case fingers = "Fingers"
        case notes = "Notes"
        case degrees = "Degrees"
        var id: Self { self }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let step = model.step {
                    header(step)
                    board(step)
                    HowToPlay(step: step)
                    HearIt(scale: step.scale)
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
        let mode = step.scale.type.mode.map { ModalScale(home: step.scale.key, mode: $0) }
        let colorNotes = mode?.changes.map(\.note).joined(separator: " and ")
        return VStack(alignment: .leading, spacing: 4) {
            Text(step.scale.name.capitalizedFirst).font(.pageTitle)
            Text(
                "\(step.position.name.capitalizedFirst). Not tied to the song's key. Roots are orange."
                    + (colorNotes.map {
                        " The \($0) that makes it \(mode?.mode.name ?? ""), a diamond."
                    } ?? "")
            )
            if let bridge = mode.flatMap(ModeGuide.bridge) { Text(bridge) }
        }
    }

    private func board(_ step: ScaleStep) -> some View {
        let notes = Fretboard.notes(of: step.scale, in: step.position)
        let highest = max(Fretboard.lastFret, notes.inPosition.map(\.fret).max() ?? 0)
        let frets = notes.inPosition.map(\.fret)
        let marked = Self.colorNotes(of: step.scale)
        return VStack(alignment: .leading, spacing: 8) {
            Picker("Show", selection: $show) {
                ForEach(DotLabel.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            FretboardView(
                notes: notes.inPosition, faded: notes.outside, frets: 0...highest,
                summary:
                    "Fretboard: \(step.title), frets \(frets.min() ?? 0) to \(frets.max() ?? 0), showing \(show.rawValue.lowercased()); the rest of the scale faded",
                labels: labels(notes.inPosition, of: step.scale),
                marked: Set(
                    notes.inPosition.filter { marked.contains(Self.pitch(of: $0)) }
                        .map { "\($0.string)-\($0.fret)" })
            )
        }
    }

    /// The dots' text, by "string-fret": none for fingers, which the board draws itself.
    private func labels(_ notes: [FretNote], of scale: Scale) -> [String: String] {
        let names = show == .notes ? scale.notes : show == .degrees ? scale.degrees : []
        guard !names.isEmpty else { return [:] }
        let byPitch = Dictionary(
            zip(scale.pitchClasses, names).map { ($0.value, $1) },
            uniquingKeysWith: { first, _ in first })
        return Dictionary(
            notes.compactMap { note in
                byPitch[Self.pitch(of: note).value].map { ("\(note.string)-\(note.fret)", $0) }
            },
            uniquingKeysWith: { first, _ in first })
    }

    /// The notes a mode changes from major or minor on its home; none for a scale.
    private static func colorNotes(of scale: Scale) -> Set<PitchClass> {
        guard let mode = scale.type.mode else { return [] }
        return Set(
            ModalScale(home: scale.key, mode: mode).changes.compactMap { PitchClass(name: $0.note) }
        )
    }

    private static func pitch(of note: FretNote) -> PitchClass {
        PitchClass(Fretboard.midi(string: note.string, fret: note.fret))
    }

    @ViewBuilder
    private var content: some View {
        switch model.mode {
        case .learning(let step, let passed):
            Text("The gate: pass all three to move on.").font(.headline)
            ForEach(step.gate, id: \.self) { part in
                if part == .ear {
                    EarCheckRow(step: step, isPassed: passed.contains(part)) { model.pass(part) }
                } else {
                    GateRow(title: step.describe(part), isPassed: passed.contains(part)) {
                        model.pass(part)
                    }
                }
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
    let title: String
    let isPassed: Bool
    let pass: () -> Void

    var body: some View {
        HStack {
            Image(systemName: isPassed ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isPassed ? .green : .secondary)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            Button(isPassed ? "Passed" : "Mark Passed", action: pass)
                .disabled(isPassed)
                .accessibilityLabel(
                    isPassed ? "Passed: \(title)" : "Mark passed: \(title)")
        }
    }
}

extension String {
    /// The string with its first letter capitalized: "open position" → "Open position".
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
