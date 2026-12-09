import Journal
import Practice
import SwiftUI
import Theory

/// The scale step's main view: the scale on a 15-fret neck with the notes
/// outside its position faded, and the gate to pass (or, on the review day,
/// a minute's review).
struct ScaleView: View {
    @Bindable var model: ScaleModel
    /// What the dots say: which finger, which note, or which degree.
    @State private var show = DotLabel.fingers
    @Environment(\.undoManager) private var undoManager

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
                    HowToPlay(step: step, part: model.partBeingPlayed)
                    HearIt(scale: step.scale)
                }
                content
                if let problem = model.problem {
                    TintedIconLabel.problem(problem)
                }
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
        }
    }

    private func header(_ step: ScaleStep) -> some View {
        let mode = step.scale.type.mode.map { ModalScale(home: step.scale.key, mode: $0) }
        let notesThatMakeTheMode = mode?.changes.map(\.note).joined(separator: " and ")
        return VStack(alignment: .leading, spacing: 4) {
            Text(step.scale.name.capitalizedFirst).font(.pageTitle)
            Text(
                "\(step.position.name.capitalizedFirst). Not tied to the song's key."
                    + (notesThatMakeTheMode.map {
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
        let marked = Self.notesThatMakeTheMode(of: step.scale)
        return VStack(alignment: .leading, spacing: 8) {
            Picker("Show", selection: $show) {
                ForEach(DotLabel.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            FretboardView(
                notes: notes.inPosition, faded: notes.outside, fadedAre: .otherPositions,
                frets: 0...highest,
                summary:
                    "Fretboard: \(step.title), frets \(frets.min() ?? 0) to \(frets.max() ?? 0), showing \(show.rawValue.lowercased()); the rest of the scale faded",
                labels: labels(notes.inPosition, of: step.scale),
                marked: Set(
                    notes.inPosition.filter { marked.contains(Self.pitch(of: $0)) }
                        .map { "\($0.string)-\($0.fret)" }),
                modeNotes: marked.count, showsKey: true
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
    private static func notesThatMakeTheMode(of scale: Scale) -> Set<PitchClass> {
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
        case .learning(let step, let gate):
            Text("The gate: 5 clean in a row pass each part. Count each run with Clean or Miss.")
                .font(.headline)
            ForEach(step.gate, id: \.self) { part in
                if part == .ear {
                    EarCheckRow(step: step, isPassed: gate.passed.contains(part)) {
                        model.pass(part)
                    }
                } else {
                    GateRow(title: step.describe(part), state: Self.state(of: part, in: gate))
                }
            }
            Button("I Know This One", action: know)
                .help("Mark the whole scale passed, if you can play it already. You can undo this.")
        case .passed(let step, let next, let known):
            TintedIconLabel.success("You passed \(step.title).", systemImage: "checkmark.seal.fill")
                .font(.headline)
            Text(Self.afterPassing(next: next, reviewDay: model.reviewDay))
            if known != nil {
                Button("Undo", action: undoKnown)
                    .help("Put the scale back as it was before you marked it known.")
            }
        case .review(_, let done):
            Text("Review: play it up and down for one minute, relaxed and even.").font(.headline)
            Button(done ? "Reviewed" : "Mark Reviewed") { model.reviewed() }
                .disabled(done)
        case .pathDone(let review):
            Text("Every scale on the path is passed.").font(.pageTitle)
            Text(
                "Each \(Self.weekday(model.reviewDay)), this step is a minute's review of the one you played longest ago."
            )
            if let review {
                Text(
                    "To play one now, review \(review.title) here, or after this session choose any scale with Choose Scale on Today."
                )
                Button("Review Now") { model.reviewNow() }
                    .help("Play \(review.title) for a minute, as the weekly review would.")
            }
        case .failed(let sentence):
            TintedIconLabel.problem(sentence)
            Text("Go on to the next step, or stop the session.")
        }
    }
}

extension ScaleView {
    /// What comes after a scale is passed: the next on the path, and the
    /// weekly review that brings passed scales back one at a time.
    static func afterPassing(next: ScaleStep?, reviewDay: Date) -> String {
        let review =
            "Each \(weekday(reviewDay)), this step is a minute's review instead, of the passed scale you played longest ago"
        guard let next else { return "That was the last scale on the path. \(review)." }
        return "Next time: \(next.title). \(review), so this one comes back in its turn."
    }

    /// The day of the week `date` falls on: "Wednesday".
    static func weekday(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide))
    }

    /// Where `part` stands in `gate`.
    fileprivate static func state(of part: GatePart, in gate: GateCoach) -> GateRow.State {
        if gate.passed.contains(part) { return .passed }
        return part == gate.current ? .now(clean: gate.streak, of: gate.target) : .next
    }

    /// Marks the scale known, which Edit › Undo can take back.
    fileprivate func know() {
        model.know()
        undoManager?.registerUndo(withTarget: model) { model in
            MainActor.assumeIsolated { model.undoKnown() }
        }
        undoManager?.setActionName("I Know This One")
    }

    fileprivate func undoKnown() {
        undoManager?.removeAllActions(withTarget: model)
        model.undoKnown()
    }
}

/// One part of the gate: what to play, and how far the coach has counted.
private struct GateRow: View {
    enum State: Equatable {
        case passed
        /// Being played: `clean` in a row of the `of` that pass it.
        case now(clean: Int, of: Int)
        case next
    }

    let title: String
    let state: State

    var body: some View {
        HStack {
            Image(systemName: state == .passed ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(state == .passed ? .green : .secondary)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            switch state {
            case .passed: Text("Passed")
            case .now(let clean, let target): Text("\(clean) of \(target) clean").monospacedDigit()
            case .next: EmptyView()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        // A row whose children are ignored has no role of its own, which
        // the audit refuses; it reads as the text it is.
        .accessibilityAddTraits(.isStaticText)
    }

    private var label: String {
        switch state {
        case .passed: "Passed: \(title)."
        case .now(let clean, let target): "Now: \(title). \(clean) of \(target) clean."
        case .next: "Next: \(title)."
        }
    }
}

extension String {
    /// The string with its first letter capitalized: "open position" → "Open position".
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// The scale step for a preview on an in-memory journal where every
/// scale in `passed` has passed its gate on `date`, with `setUp` done.
@MainActor
private func scaleStepPreview(
    _ choice: Drill.ScaleChoice, passed: [ScaleStep] = [], on date: Date = .now,
    setUp: (ScaleModel) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.empty()
    let model: ScaleModel?
    if let journal = library.journal, let person = library.person {
        library.problems.attempt(.notSaved("the preview's passed scales")) {
            for step in passed {
                let parts = Set(step.gate.map(\.rawValue))
                for part in parts {
                    try journal.pass(part, of: step.id, allParts: parts, for: person, at: date)
                }
            }
        }
        model = ScaleModel(journal: journal, person: person, choice: choice, on: date)
    } else {
        model = nil
    }
    if let model { setUp(model) }
    return Group {
        if let model { ScaleView(model: model) }
    }
    .environment(ScaleListener(offline: true))
    .environment(MetronomeModel(offline: true))
    // The size of a session's step beside its list, at the window's
    // default size.
    .frame(width: 700, height: 680)
}

extension ScaleStep {
    /// G Mixolydian in the open G major shape: a mode, with the note that makes it.
    fileprivate static let gMixolydian = ScaleStep(
        Scale(key: PitchClass(7), type: .mixolydian), .open)
}

#Preview("The first scale on the path") {
    scaleStepPreview(.nextOnPath)
}

#Preview("Three clean runs of five") {
    scaleStepPreview(.nextOnPath) { model in
        for _ in 1...3 { model.record(.clean, tempoBPM: 80) }
    }
}

#Preview("Marked known, with Undo") {
    scaleStepPreview(.nextOnPath) { $0.know() }
}

#Preview("A mode's gate, part passed") {
    scaleStepPreview(.chosen(.gMixolydian)) { model in
        if let part = model.step?.gate.first { model.pass(part) }
    }
}

#Preview("A scale just passed") {
    scaleStepPreview(.nextOnPath) { model in
        for part in model.step?.gate ?? [] { model.pass(part) }
    }
}

#Preview("A passed scale's minute of review") {
    scaleStepPreview(.chosen(.gMixolydian), passed: [.gMixolydian])
}

#Preview("Every scale passed") {
    scaleStepPreview(.nextOnPath, passed: ScalePath.beginner, on: notTheReviewDay)
}

#Preview("Every scale passed, one reviewed now") {
    scaleStepPreview(.nextOnPath, passed: ScalePath.beginner, on: notTheReviewDay) {
        $0.reviewNow()
    }
}

#Preview("The last scale just passed") {
    scaleStepPreview(.nextOnPath, passed: Array(ScalePath.beginner.dropLast()), on: notTheReviewDay)
    { model in
        for part in model.step?.gate ?? [] { model.pass(part) }
    }
}

/// Today, or tomorrow when today is the review day, which brings a passed
/// scale back instead.
private var notTheReviewDay: Date {
    WarmUp.exercise(on: .now) == .loosening ? Date.now.addingTimeInterval(86_400) : .now
}

#Preview("A mode's gate, dark") {
    scaleStepPreview(.chosen(.gMixolydian))
        .preferredColorScheme(.dark)
}
