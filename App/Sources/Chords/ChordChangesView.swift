import Library
import Practice
import PracticeVocabulary
import SwiftUI
import Theory

/// The chord changes step (docs/design.md, *Guided step views*): choose a
/// way to play each of the song's chords (or the two chosen), then drill
/// the changes a minute at a time.
struct ChordChangesView: View {
    @Bindable var model: ChordStepModel
    /// Opens Choose Changes, to drill others in the step.
    let choose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Chord changes").pageTitleStyle()
                        Spacer()
                        Button("Choose Changes…", action: choose)
                            .help("Practice other chord changes in this step")
                    }
                    Text(subtitle)
                }
                Picker("Part", selection: $model.tab) {
                    Text("1. Choose Shapes").tag(ChordStepModel.Tab.shapes)
                    Text("2. Practice Changes").tag(ChordStepModel.Tab.changes)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                switch model.tab {
                case .shapes: ShapesTab(model: model)
                case .changes: ChangesTab(model: model)
                }
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
        }
        .onAppear { model.readSongAgain() }
    }

    private var subtitle: String {
        switch model.source {
        case .song(let song): song.name
        case .pair(let change): "\(change.from.symbol) to \(change.to.symbol)"
        }
    }
}

/// The song's chords and, for each, its ways to play it.
private struct ShapesTab: View {
    @Bindable var model: ChordStepModel
    @State private var isEditing = false
    @State private var text = ""

    var body: some View {
        if model.song != nil {
            SongKeyRow(model: model)
            progression
            if let lead = model.outsideChordsLead {
                OutsideChordLines(lead: lead, lines: model.outsideChords)
            }
        }
        if model.chords.capos.count > 1 {
            capo
        }
        if let mismatch = model.capoMismatch {
            TintedIconLabel.problem(Self.sentence(for: mismatch, yourCapo: model.yourCapo))
                .fixedSize(horizontal: false, vertical: true)
        }
        if !model.chords.chords.isEmpty {
            Text(
                "On each box the numbers are fingers, 1 the first (index) to 4 the little finger; × means don't play that string, ○ play it open. "
                    + (model.capo > 0
                        ? "Under it, each string's fret from the low E, counted from the capo: 0 is the capo itself."
                        : "Under it, each string's fret, from the low E.")
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        ForEach(model.chords.chords, id: \.self) { chord in
            VStack(alignment: .leading, spacing: 8) {
                Text(chord.symbol).font(.title2.bold())
                // Rows that wrap, so no way is hidden past the window's edge.
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 170), spacing: 12, alignment: .top)],
                    alignment: .leading, spacing: 12
                ) {
                    ForEach(model.ways(toPlay: chord)) { way in
                        WayButton(
                            chord: chord, way: way,
                            isChosen: model.voicing(for: chord)?.id == way.id
                        ) { model.choose(way, for: chord) }
                    }
                }
                // The grid is a group of its own, which needs a name.
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Ways to play \(chord.symbol)")
            }
        }
    }

    /// The one capo every chord is played behind: a capo stays on for the
    /// whole song, so the shapes offered are those behind it.
    private var capo: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker(
                "Capo",
                selection: Binding(get: { model.capo }, set: { model.useCapo($0) })
            ) {
                ForEach(model.chords.capos, id: \.self) { fret in
                    Text(fret == 0 ? "No Capo" : "Fret \(fret)").tag(fret)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Text(capoLine).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// What to do when the capo on the person's guitar, at `yourCapo`,
    /// isn't the one the shapes are for.
    private static func sentence(for mismatch: SongChords.CapoMismatch, yourCapo: Int) -> String {
        let yours = "Your capo is at fret \(yourCapo)"
        switch mismatch {
        case .noShape(let chord):
            return
                "\(yours), where \(chord.symbol) has no open shape: take it off for these shapes."
        case .shapesChosen(capo: 0):
            return
                "\(yours), but the shapes chosen for this song are played without one: take it off, or choose Fret \(yourCapo) above."
        case .shapesChosen(let capo):
            return
                "\(yours), but the shapes chosen for this song are for fret \(capo): move it there, or choose Fret \(yourCapo) above."
        }
    }

    /// What the capo does to the chords shown: "With a capo at fret 3 you
    /// play E and A shapes; they sound as G and C."
    private var capoLine: String {
        let shapes = model.shapesBehindTheCapo
        guard model.capo > 0, let first = shapes.first else {
            return "A capo stays on for the whole song and becomes your nut: clip it just behind a "
                + "fret, then check your tuning, and play open shapes above it, counting frets from "
                + "the capo."
        }
        let fret = "With a capo at fret \(model.capo),"
        guard shapes.count > 1 else {
            return
                "\(fret) you play the \(first.shape.symbol) shape; it sounds as \(first.sounds.symbol)."
        }
        let played = shapes.map(\.shape.symbol).formatted(.list(type: .and))
        let heard = shapes.map(\.sounds.symbol).formatted(.list(type: .and))
        return "\(fret) you play \(played) shapes; they sound as \(heard)."
    }

    /// The song's progression, and editing it.
    @ViewBuilder
    private var progression: some View {
        HStack {
            Text(
                model.chords.progression.isEmpty
                    ? "No chords yet." : "Chords: \(model.progressionText)"
            )
            .font(.headline)
            Button(model.chords.progression.isEmpty ? "Add Chords…" : "Edit Chords…") {
                text = model.progressionText
                model.startTypingChords()
                isEditing = true
            }
            .popover(named: "The song's chords", isPresented: $isEditing, arrowEdge: .bottom) {
                ProgressionEditor(
                    text: $text, problem: model.chordsProblem, save: saveChords,
                    cancel: { isEditing = false })
            }
        }
        if let suggestion = model.suggestion {
            suggested(suggestion)
        } else if model.chords.progression.isEmpty {
            Text("Type the song's chords to choose how to play each one and drill its changes.")
        }
    }

    /// Saves the chords typed and closes the field, or says why not: under
    /// the field, and to VoiceOver, whose focus stays in the field.
    private func saveChords() {
        if model.setProgression(text) {
            isEditing = false
        } else if let problem = model.chordsProblem {
            AccessibilityNotification.Announcement(Spelling.spoken(problem)).post()
        }
    }

    /// The loop found in the song, to use as its chords, and any chord in
    /// it outside the key, to check by ear.
    @ViewBuilder
    private func suggested(_ suggestion: [Chord]) -> some View {
        HStack {
            Text("Found in the song: \(suggestion.map(\.symbol).joined(separator: " "))")
            Button("Use These Chords") { model.useSuggestion() }
        }
        if let line = model.checkByEarLine {
            Text(line)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Spelling.spoken(line))
            HStack {
                ForEach(model.changesToCheckByEar, id: \.self) { change in
                    let title = "Hear \(change.from.symbol) to \(change.to.symbol)"
                    Button(title, systemImage: "speaker.wave.2") { model.hear(change) }
                        .accessibilityLabel(Spelling.spoken(title))
                }
            }
        }
    }
}

/// Typing the song's chords, with why a chord typed isn't known under
/// the field, where the person typing sees it.
private struct ProgressionEditor: View {
    @Binding var text: String
    let problem: String?
    let save: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("The song's chords in order, like G D Em C").font(.headline)
            // Its title shows nowhere outside a form, and the audit found
            // the field nameless without a label of its own.
            TextField("Chords", text: $text, prompt: Text("G D Em C"))
                .accessibilityLabel("The song's chords")
                .onSubmit(save)
            if let problem {
                TintedIconLabel.problem(problem)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .frame(width: 320)
        .padding()
    }
}

/// One way to play a chord: its diagram, chart, note and difficulty.
private struct WayButton: View {
    let chord: Chord
    let way: Voicing
    let isChosen: Bool
    let choose: () -> Void

    private var difficulty: String { ["Easy", "Medium", "Hard"][way.difficulty - 1] }

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 6) {
                // Two lines kept for every title, so the boxes in a row
                // line up whichever titles wrap.
                HStack(alignment: .top, spacing: 4) {
                    Text(way.title).font(.headline).lineLimit(2, reservesSpace: true)
                    Spacer(minLength: 0)
                    // A shape, not only the border's color, marks the
                    // chosen way, in the label color, which holds whatever
                    // accent the person chose; VoiceOver hears it as
                    // selected.
                    if isChosen {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.primary)
                            .accessibilityHidden(true)
                    }
                }
                ChordDiagramView(voicing: way)
                Text(way.fretsByString).font(.callout.monospaced())
                Text(difficulty).font(.caption.bold())
                Text(way.note).font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // As tall as the row's tallest, so a row's cards end together.
            .frame(width: 150, alignment: .topLeading)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(10)
            .background(
                isChosen ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.clear),
                in: .rect(cornerRadius: 10)
            )
            // The chosen card is edged in the label color over the faint
            // accent, as a chosen lesson is, so it holds whatever accent
            // the person chose: the accent alone is 1.5:1 in yellow. The
            // edge measures 17.4:1 on the page in yellow, 17.7:1 in
            // graphite and 13.8:1 dark (this file's choosing previews).
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        isChosen ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary.opacity(0.3)),
                        lineWidth: isChosen ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "\(chord.symbol), \(way.title): \(way.note) \(way.fretsByString), \(difficulty)"
        )
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// The song's changes, slowest first, and the one-minute drill.
private struct ChangesTab: View {
    @Bindable var model: ChordStepModel

    var body: some View {
        if model.ranked.isEmpty {
            Text("Add at least two chords in Choose Shapes to practice changing between them.")
        }
        ForEach(model.ranked, id: \.change) { ranked in
            Button {
                model.select(ranked.change)
            } label: {
                HStack {
                    Text("\(ranked.change.from.symbol) → \(ranked.change.to.symbol)").font(
                        .headline)
                    if let frequency = frequency(ranked) {
                        Text(frequency)
                    }
                    Spacer()
                    Text(scoreText(ranked.change))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                [
                    "\(ranked.change.from.symbol) to \(ranked.change.to.symbol)",
                    frequency(ranked), scoreText(ranked.change),
                ]
                .compactMap { $0 }.joined(separator: ", ")
            )
            .accessibilityAddTraits(model.selected == ranked.change ? .isSelected : [])
        }
        if let change = model.selected {
            Divider()
            drill(change)
        }
    }

    /// "4 times in the song", for a song's change; nil for a pair chosen
    /// on its own, which comes in no song.
    private func frequency(_ ranked: RankedChange) -> String? {
        guard case .song = model.source else { return nil }
        return ranked.frequency == 1 ? "Once in the song" : "\(ranked.frequency) times in the song"
    }

    private func scoreText(_ change: ChordChange) -> String {
        lastAndBest(change) ?? "Not drilled yet"
    }

    /// "Last 18, best 21"; nil before the change's first minute.
    private func lastAndBest(_ change: ChordChange) -> String? {
        model.scores[change.id].map { "Last \($0.last), best \($0.best)" }
    }

    /// A chord's box with its name under it: "G", or for a capo shape
    /// "G: E shape, capo 3".
    private func box(_ chord: Chord, _ voicing: Voicing) -> some View {
        VStack(spacing: 4) {
            ChordDiagramView(voicing: voicing)
            Text(Self.name(chord, voicing)).font(.headline)
        }
    }

    private static func name(_ chord: Chord, _ voicing: Voicing) -> String {
        guard case .capo(let fret, let shape) = voicing.kind else { return chord.symbol }
        return "\(chord.symbol): \(shape.symbol) shape, capo \(fret)"
    }

    @ViewBuilder
    private func drill(_ change: ChordChange) -> some View {
        // The change's sound under its two boxes, as part of them.
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 24) {
                if let first = model.voicing(for: change.from) {
                    box(change.from, first)
                }
                Image(systemName: "arrow.right").accessibilityHidden(true)
                if let second = model.voicing(for: change.to) {
                    box(change.to, second)
                }
            }
            Button("Hear the Change", systemImage: "speaker.wave.2") { model.hear(change) }
        }
        MinuteDrillView(model: model, score: lastAndBest(change))
    }
}

extension ChordChange {
    /// G to C, the first change most guitarists learn: for previews.
    fileprivate static let gToC = ChordChange(
        from: Chord(root: PitchClass(7), quality: .major),
        to: Chord(root: PitchClass(0), quality: .major))

    /// Bm to F♯m, two of the first minor barre chords: for previews.
    fileprivate static let bmToFSharpM = ChordChange(
        from: Chord(root: PitchClass(11), quality: .minor),
        to: Chord(root: PitchClass(6), quality: .minor))
}

/// The chord step for a preview on an in-memory journal, made ready by
/// `setUp`.
@MainActor
private func chordStepPreview(
    _ source: ChordStepModel.Source, setUp: (ChordStepModel) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.empty()
    let journal = library.journal
    let model: ChordStepModel? =
        if let person = library.person {
            ChordStepModel(
                journal: journal, problems: library.problems.owned(by: nil), person: person,
                source: source, silent: true, pitchOfA: { .standard })
        } else {
            nil
        }
    if let model { setUp(model) }
    return Group {
        if let model { ChordChangesView(model: model) {} }
    }
    .environment(MetronomeModel(offline: true))
    .frame(width: 900, height: 700)
}

#Preview("Two chords, choosing shapes") {
    chordStepPreview(.pair(.gToC))
}

#Preview("Bm and F♯m, choosing shapes") {
    chordStepPreview(.pair(.bmToFSharpM))
}

#Preview("Two chords behind a capo, choosing shapes") {
    chordStepPreview(.pair(.gToC)) { $0.useCapo(3) }
}

#Preview("Your capo at fret 3, where C♯m has no shape") {
    chordStepPreview(.song(PreviewLibrary.typicalSong)) { model in
        _ = model.setProgression("G C#m")
        model.followYourCapo(3)
    }
}

#Preview("Your capo at fret 3: the shapes behind it") {
    chordStepPreview(.song(PreviewLibrary.typicalSong)) { model in
        _ = model.setProgression("G C")
        model.followYourCapo(3)
    }
}

#Preview("A D major song's chords outside its key") {
    chordStepPreview(.song(PreviewLibrary.typicalSong)) { model in
        _ = model.setProgression("D C G E7 A")
        model.chooseKey(ModalScale(home: PitchClass(2), mode: .ionian))
    }
}

#Preview("Two chords, ready for a minute") {
    chordStepPreview(.pair(.gToC)) { $0.tab = .changes }
}

#Preview("Capo shapes, ready for a minute") {
    chordStepPreview(.pair(.gToC)) { model in
        model.useCapo(3)
        model.tab = .changes
    }
}

#Preview("A minute running") {
    chordStepPreview(.pair(.gToC)) { model in
        model.tab = .changes
        model.startDrill()
    }
}

#Preview("Counting the clean changes") {
    chordStepPreview(.pair(.gToC)) { model in
        model.tab = .changes
        model.startDrill(at: .now.addingTimeInterval(-61))
        model.tick()
    }
}

#Preview("A minute saved") {
    chordStepPreview(.pair(.gToC)) { model in
        model.tab = .changes
        model.startDrill(at: .now.addingTimeInterval(-61))
        model.tick()
        model.saveDrill(21)
    }
}

#Preview("A song with no chords yet") {
    chordStepPreview(.song(PreviewLibrary.typicalSong))
}

#Preview("Typing a chord it doesn't know") {
    @Previewable @State var text = "G D H C"
    ProgressionEditor(
        text: $text,
        problem: "PracticeKit doesn't know H. Did you mean B? H is the German name for B.",
        save: {}, cancel: {})
}

#Preview("Two chords, choosing shapes, dark") {
    chordStepPreview(.pair(.gToC))
        .preferredColorScheme(.dark)
}

#Preview("Two chords, choosing shapes, a yellow accent") {
    chordStepPreview(.pair(.gToC))
        .markAccent(.yellow)
}

#Preview("Two chords, choosing shapes, a graphite accent") {
    chordStepPreview(.pair(.gToC))
        .markAccent(.gray)
}
