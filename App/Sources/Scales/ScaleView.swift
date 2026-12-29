import Journal
import Practice
import SwiftUI
import Theory

/// The scale step's main view: the scale on a 15-fret neck with the notes
/// outside its position faded, and the gate to pass (or, on the review day,
/// a minute's review).
struct ScaleView: View {
    @Bindable var model: ScaleModel
    /// Works on another scale in the step.
    let choose: (Drill.ScaleChoice) -> Void
    /// What the dots say: which finger, which note, or which degree.
    @State private var show = DotLabel.fingers
    @Environment(\.undoManager) private var undoManager
    /// Whether the step takes a change: not while its session is paused
    /// or has ended, under its summary.
    @Environment(\.isEnabled) private var isEnabled

    enum DotLabel: String, CaseIterable, Identifiable {
        case fingers = "Fingers"
        case notes = "Notes"
        case degrees = "Degrees"
        var id: Self { self }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // The check names its scale itself, ahead of the step's.
                if model.check == nil {
                    if let result = model.coldRunResult {
                        ColdRunResultLine(result: result, cleanToPass: model.rules.cleanToPass)
                    }
                    if let step = model.step {
                        if model.showsTheScale {
                            header(step)
                            scale(step)
                        } else {
                            // Only its name, as the check before a step's
                            // own work: the lines about a mode's notes
                            // would give the run away.
                            Text("From memory: \(step.title)").pageTitleStyle()
                        }
                    }
                }
                content
                if let problem = model.problem {
                    TintedIconLabel.problem(problem)
                }
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
        }
        // On the step, not its button, so the Session menu opens it
        // whatever the step shows.
        .sheet(isPresented: $model.isChoosing) {
            ScaleChooser(
                initial: model.step, pathTitle: model.pathTitle(), songScale: model.songScale,
                modesStillToDo: model.modesStillToDo
            ) { drill in
                if case .scale(let choice) = drill { choose(choice) }
                model.isChoosing = false
            }
        }
        .onAppear { if isEnabled { openUndo(on: undoManager) } }
        .onChange(of: undoManager) { _, undoManager in
            if isEnabled { openUndo(on: undoManager) }
        }
        // Nor while the step takes no change: Edit › Undo would un-know a
        // scale the dimmed step can't, or one the summary has counted.
        .onChange(of: isEnabled) { _, isEnabled in
            if isEnabled { openUndo(on: undoManager) } else { model.undo.close() }
        }
        // Undo can't show what it changed once the step has gone, and the
        // session that holds the model may go with it.
        .onDisappear { model.undo.close() }
    }

    /// Offers Edit › Undo on `undoManager`, the window's: I Know This One
    /// again if the step still shows its Undo.
    private func openUndo(on undoManager: UndoManager?) {
        model.undo.open(on: undoManager)
        Self.offerUndoKnown(on: model)
    }

    private func header(_ step: ScaleStep) -> some View {
        let mode = step.scale.type.mode.map { ModalScale(home: step.scale.key, mode: $0) }
        let line = [
            "\(step.placeOnTheNeck).",
            model.songScale?.line(practicing: step),
            mode.flatMap(Self.diamonds),
        ]
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(step.scale.name.capitalizedFirst).pageTitleStyle()
                Spacer()
                // A recall plays the scale the day worked on.
                if model.job == .work { chooseButton }
            }
            Text(line.compactMap(\.self).joined(separator: " "))
            if let bridge = mode.flatMap(ModeGuide.bridge) { Text(bridge) }
        }
    }

    /// Opens Choose Scale, to work on another scale in the step.
    private var chooseButton: some View {
        Button("Choose Scale…") { model.isChoosing = true }
            .help("Practice another scale in this step: its home note, type and place on the neck.")
    }

    /// What the neck's diamonds mark: "The diamond marks F, the note that
    /// makes it Mixolydian."; nil for a mode with no note changed.
    private static func diamonds(of modal: ModalScale) -> String? {
        let notes = modal.changes.map(\.note)
        guard let last = notes.last else { return nil }
        let marked =
            notes.count > 1 ? notes.dropLast().joined(separator: ", ") + " and \(last)" : last
        return notes.count > 1
            ? "The diamonds mark \(marked), the notes that make it \(modal.mode.name)."
            : "The diamond marks \(marked), the note that makes it \(modal.mode.name)."
    }

    /// The scale on the neck, how to play it (folded away in a review,
    /// where the minute is the work) and its sound: a mode's sound first,
    /// as its gate tests the ear, a scale's after the hands.
    @ViewBuilder
    private func scale(_ step: ScaleStep) -> some View {
        board(step)
        if step.scale.type.mode == nil {
            howToPlay(step)
            HearIt(scale: step.scale)
        } else {
            HearIt(scale: step.scale)
            howToPlay(step)
        }
    }

    @ViewBuilder
    private func howToPlay(_ step: ScaleStep) -> some View {
        if case .review = model.mode {
            FoldedHowToPlay(step: step)
        } else {
            HowToPlay(step: step, part: model.partBeingPlayed, passed: model.passedOn)
        }
    }

    private func board(_ step: ScaleStep) -> some View {
        let notes = Fretboard.notes(of: step.scale, in: step.position)
        let highest = max(Fretboard.lastFret, notes.inPosition.map(\.fret).max() ?? 0)
        let frets = notes.inPosition.map(\.fret)
        let marked = Self.notesThatMakeTheMode(of: step.scale)
        let box = step.pentatonicBox
        return VStack(alignment: .leading, spacing: 8) {
            // "Show:", as a label before a control reads on a Mac and on
            // the player; VoiceOver hears the picker's own name once.
            HStack(alignment: .firstTextBaseline) {
                Text("Show:").accessibilityHidden(true)
                Picker("Show", selection: $show) {
                    ForEach(DotLabel.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            FretboardView(
                notes: notes.inPosition, faded: notes.outside, fadedAre: .otherPositions,
                frets: 0...highest,
                summary:
                    "Fretboard: \(step.title), frets \(frets.min() ?? 0) to \(frets.max() ?? 0), showing \(show.rawValue.lowercased()); the rest of the scale faded",
                labels: labels(notes.inPosition, of: step.scale),
                marked: Set(
                    notes.inPosition.filter { marked.contains(Self.pitch(of: $0)) }
                        .map { "\($0.string)-\($0.fret)" }),
                markedAre: step.scale.type.mode.flatMap {
                    ModalScale(home: step.scale.key, mode: $0).whatMakesIt
                },
                squared: Set(
                    notes.inPosition.filter { note in
                        box.map { !$0.step.scale.contains(Self.pitch(of: note)) } ?? false
                    }
                    .map { "\($0.string)-\($0.fret)" }),
                addedAre: box.map {
                    "Not in \($0.step.scale.name)'s \($0.step.placeName): added by \(step.scale.name)"
                },
                showsKey: true
            )
        }
    }

    /// The dots' text, by "string-fret": none for fingers, which the board draws itself.
    private func labels(_ notes: [FretNote], of scale: Scale) -> [String: String] {
        let names =
            switch show {
            case .notes: scale.notes
            case .degrees: scale.degrees
            default: [String]()
            }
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

    /// The gate's heading: a scale's, or a mode's, which has an ear check.
    private static func gateHeading(_ step: ScaleStep) -> String {
        step.gate.contains(.ear) ? "To pass this mode" : "To pass this scale"
    }

    /// What passes `step`: each part played clean in a row, and a mode's
    /// ear check, which the app grades.
    private static func gateRule(_ step: ScaleStep, cleanToPass: Int) -> String {
        let played =
            "Play each part \(cleanToPass) times clean in a row, at its tempo or faster, counting each run with Clean or Miss"
        let row = " A miss starts the row again; a slower run or a rest leaves it where it is."
        guard step.gate.contains(.ear) else { return played + "." + row }
        return played
            + ", and get \(EarCheck.needed) of \(EarCheck.roundCount) right in the ear check." + row
    }

    @ViewBuilder
    private var content: some View {
        switch model.mode {
        case .checking(let check, _):
            ScaleCheckView(step: check, nextMissSlips: model.nextMissSlips(check))
        case .learning(let step, let gate):
            // A short heading, and what it takes under it.
            Text(Self.gateHeading(step)).font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(Self.gateRule(step, cleanToPass: model.rules.cleanToPass))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(step.gate, id: \.self) { part in
                if part == .ear {
                    EarCheckRow(step: step, isPassed: gate.passed.contains(part)) {
                        model.pass(part)
                    }
                    // Its rounds are the scale's it began on: another
                    // chosen starts its own check.
                    .id(step.id)
                } else {
                    GateRow(
                        title: step.describe(part),
                        state: Self.state(of: part, in: gate, passedOn: model.partsPassedOn[part]))
                }
            }
            if let heldRun = model.heldRun {
                Text(heldRun)
            }
            Button("I Know This One", action: know)
                .help(
                    "Mark the whole scale passed, if you can play it already. Undo takes it back "
                        + "until you leave this step.")
            if let stretch = model.pathStretch {
                ScalePathCard(stretch: stretch)
            }
        case .passed(let step, let next, let known):
            TintedIconLabel.success("You passed \(step.title).", systemImage: "checkmark.seal.fill")
                .font(.headline)
            Text(
                Self.afterPassing(
                    step, next: next, reviewDay: model.reviewDay,
                    checkDays: model.rules.scaleCheckDays))
            if known != nil {
                Button("Undo", action: undoKnown)
                    .help("Put the scale back as it was before you marked it known.")
            }
        case .review(let step, let minute, let coldRun):
            ReviewMinuteView(model: model, step: step, minute: minute, coldRun: coldRun)
        case .pathDone(let review):
            Text("Every scale on the path is passed.").pageTitleStyle()
            Text(
                "Each \(Self.weekday(model.reviewDay)), this step is a minute's review of the one you played longest ago."
            )
            if let review {
                Text("To play one now, review \(review.title) here, or choose any scale.")
                Button("Review Now") { model.reviewNow() }
                    .help("Play \(review.title) for a minute, as the weekly review would.")
            }
            chooseButton
        case .failed(let sentence):
            TintedIconLabel.problem(sentence)
            Text("Go on to the next step, or stop the session.")
        }
    }
}

extension ScaleView {
    /// What comes after `step` is passed: when it comes back, from memory
    /// on `checkDays` and then in the weekly turn, and the path's next
    /// (for the path's own, as what comes next time).
    static func afterPassing(
        _ step: ScaleStep, next: ScaleStep?, reviewDay: Date, checkDays: [Int]
    ) -> String {
        // Named, since the next scale is named beside it.
        let comesBack =
            "You'll play \(step.titleInASentence) from memory in \(list(checkDays)) days, then in the \(weekday(reviewDay)) review, in turn with your other passed scales."
        guard ScalePath.beginner.contains(step) else {
            return next.map { "\(comesBack) Next on your path: \($0.title)." } ?? comesBack
        }
        guard let next else { return "That was the last scale on the path. \(comesBack)" }
        return "\(comesBack) Next time: \(next.title)."
    }

    /// "1, 3, 7 and 21".
    private static func list(_ numbers: [Int]) -> String {
        let words = numbers.map(String.init)
        guard let last = words.last, words.count > 1 else { return words.first ?? "" }
        return words.dropLast().joined(separator: ", ") + " and " + last
    }

    /// The day of the week `date` falls on: "Wednesday".
    static func weekday(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide))
    }

    /// Where `part` stands in `gate`.
    private static func state(
        of part: GatePart, in gate: GateCoach, passedOn day: Date?
    ) -> GateRow.State {
        if gate.passed.contains(part) { return .passed(on: day) }
        return part == gate.current ? .now(clean: gate.streak, of: gate.target) : .next
    }

    /// Marks the scale known, which Edit › Undo can take back.
    fileprivate func know() {
        model.know()
        Self.offerUndoKnown(on: model)
    }

    /// Offers Edit › Undo I Know This One on `model` while it shows the
    /// scale marked known, not when marking it couldn't be saved; once
    /// undone, Edit › Redo, which marks it known again and offers the
    /// Undo anew.
    private static func offerUndoKnown(on model: ScaleModel) {
        guard case .passed(_, _, .some) = model.mode else { return }
        model.undo.offer("I Know This One") { [weak model] in
            guard let model, case .passed(let undoneStep, _, .some) = model.mode else { return }
            model.undoKnown()
            // Not undone (its save failed, which the step says): nothing
            // to redo.
            guard case .learning = model.mode else { return }
            model.undo.offer("I Know This One") { [weak model] in
                // Only the scale undone: one chosen since isn't Redo's to mark.
                guard let model, case .learning(let shown, _) = model.mode, shown == undoneStep
                else { return }
                model.know()
                offerUndoKnown(on: model)
            }
        }
    }

    fileprivate func undoKnown() {
        model.undo.withdraw()
        model.undoKnown()
    }
}

/// The scale step for a preview on an in-memory journal where every
/// scale in `passed` passed its gate `daysAgo` days before `date` (by
/// default long enough ago to be past its checks, in the weekly turn),
/// with `setUp` done, `height` tall.
@MainActor
private func scaleStepPreview(
    _ choice: Drill.ScaleChoice, passed: [ScaleStep] = [], daysAgo: Int = 30,
    on date: Date = .now, height: CGFloat = 680, setUp: (ScaleModel) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.empty()
    let model: ScaleModel?
    let journal = library.journal
    if let person = library.person {
        let passedAt = date.addingTimeInterval(-Double(daysAgo) * 86_400)
        library.problems.attempt(.notSaved("the preview's passed scales")) {
            for step in passed {
                let parts = Set(step.gate.map(\.rawValue))
                for part in parts {
                    try journal.pass(part, of: step.id, allParts: parts, for: person, at: passedAt)
                }
            }
        }
        model = ScaleModel(journal: journal, person: person, choice: choice, on: date)
    } else {
        model = nil
    }
    if let model { setUp(model) }
    return framed(model, height: height)
}

/// A long day's last stretch: the path's first scale recalled, set up by
/// `setUp`.
@MainActor
private func scaleRecallPreview(setUp: (ScaleModel) -> Void = { _ in }) -> some View {
    let library = PreviewLibrary.empty()
    let model = library.person.map {
        ScaleModel(journal: library.journal, person: $0, recalling: ScalePath.beginner[0])
    }
    if let model { setUp(model) }
    return framed(model)
}

/// `model`'s step, as a session shows it, `height` tall: by default a
/// session's step beside its list, at the window's default size.
@MainActor
private func framed(_ model: ScaleModel?, height: CGFloat = 680) -> some View {
    Group {
        if let model { ScaleView(model: model) { model.choose($0) } }
    }
    .environment(ScaleListener(offline: true, pitchOfA: { .standard }))
    .environment(MetronomeModel(offline: true))
    .frame(width: 700, height: height)
}

extension ScaleStep {
    /// G Mixolydian in the open G major shape: a mode, with the note that makes it.
    fileprivate static let gMixolydian = ScaleStep(
        Scale(key: PitchClass(7), type: .mixolydian), .open)
    /// D major in position 1: a scale off the path, chosen on Today.
    fileprivate static let dMajor = ScaleStep(Scale(key: PitchClass(2), type: .major), .number(1))
}

#Preview("The first scale on the path") {
    scaleStepPreview(.nextOnPath)
}

#Preview("The song's own scale") {
    scaleStepPreview(.chosen(.gMixolydian)) {
        $0.songScale = SongScale(
            songName: "Harbor Road", confirmed: ModalScale(home: PitchClass(7), mode: .mixolydian),
            shift: .none, passed: [])
    }
}

#Preview("Another scale, the song's named") {
    scaleStepPreview(.chosen(.dMajor)) {
        $0.songScale = SongScale(
            songName: "Harbor Road", confirmed: ModalScale(home: PitchClass(7), mode: .mixolydian),
            shift: .none, passed: [])
    }
}

#Preview("Three clean runs of five") {
    scaleStepPreview(.nextOnPath) { model in
        for _ in 1...3 { model.record(.clean, tempoBPM: 80) }
    }
}

#Preview("A slower clean run holds the count") {
    scaleStepPreview(.nextOnPath) { model in
        for _ in 1...3 { model.record(.clean, tempoBPM: 80) }
        model.record(.clean, tempoBPM: 70)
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

// Tall enough to show the ear check under the parts played.
#Preview("A mode's gate, its ear check in view") {
    scaleStepPreview(.chosen(.gMixolydian), height: 1250)
}

#Preview("A scale just passed") {
    scaleStepPreview(.nextOnPath) { model in
        for part in model.step?.gate ?? [] { model.pass(part) }
    }
}

#Preview("A scale off the path just passed") {
    scaleStepPreview(.chosen(.dMajor)) { $0.know() }
}

#Preview("Passed yesterday, played from memory first") {
    scaleStepPreview(.nextOnPath, passed: [ScalePath.beginner[0]], daysAgo: 1)
}

#Preview("Clean from memory, then the next scale") {
    scaleStepPreview(.nextOnPath, passed: [ScalePath.beginner[0]], daysAgo: 1) {
        $0.recordColdRun(.clean)
    }
}

#Preview("A review, before its run from memory") {
    scaleStepPreview(.chosen(.gMixolydian), passed: [.gMixolydian])
}

#Preview("A review counting in") {
    // A long count-in, so the preview holds it.
    scaleStepPreview(.chosen(.gMixolydian), passed: [.gMixolydian]) {
        $0.startReview(countIn: 600)
    }
}

#Preview("A review's minute, its run from memory clean") {
    scaleStepPreview(.chosen(.gMixolydian), passed: [.gMixolydian]) { model in
        model.startReview()
        model.recordColdRun(.clean)
    }
}

#Preview("A review missed from memory") {
    scaleStepPreview(.chosen(.gMixolydian), passed: [.gMixolydian]) { model in
        model.startReview()
        model.recordColdRun(.miss)
    }
}

#Preview("A long day's last stretch: from memory first") {
    scaleRecallPreview()
}

#Preview("A long day's last stretch: phrases after a clean run") {
    scaleRecallPreview { model in
        model.startReview()
        model.recordColdRun(.clean)
    }
}

#Preview("A long day's last stretch: missed from memory") {
    scaleRecallPreview { model in
        model.startReview()
        model.recordColdRun(.miss)
    }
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
