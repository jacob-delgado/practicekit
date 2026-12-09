import Practice
import SwiftUI
import Theory

/// The chord changes step (docs/design.md, *Guided step views*): choose a
/// way to play each of the song's chords (or the two chosen), then drill
/// the changes a minute at a time.
struct ChordChangesView: View {
    @Bindable var model: ChordStepModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Chord changes").font(.pageTitle)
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
                if let problem = model.problem {
                    TintedIconLabel.problem(problem)
                }
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
        }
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
        }
        if model.chords.capos.count > 1 {
            capo
        }
        ForEach(model.chords.chords, id: \.self) { chord in
            VStack(alignment: .leading, spacing: 8) {
                Text(chord.symbol).font(.title2.bold())
                // Rows that wrap, so no way is hidden past the window's edge.
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 170), spacing: 12, alignment: .top)],
                    alignment: .leading, spacing: 12
                ) {
                    ForEach(model.chords.ways(toPlay: chord)) { way in
                        WayButton(
                            chord: chord, way: way,
                            isChosen: model.chords.voicing(for: chord)?.id == way.id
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
                selection: Binding(get: { model.chords.capo }, set: { model.useCapo($0) })
            ) {
                ForEach(model.chords.capos, id: \.self) { fret in
                    Text(fret == 0 ? "No Capo" : "Fret \(fret)").tag(fret)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Text(
                "A capo stays on for the whole song, so every chord is played behind the same one.")
        }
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
                isEditing = true
            }
            .popover(isPresented: $isEditing, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("The song's chords in order, like G D Em C").font(.headline)
                    TextField("Chords", text: $text, prompt: Text("G D Em C"))
                        .frame(width: 320)
                        .onSubmit { if model.setProgression(text) { isEditing = false } }
                    HStack {
                        Spacer()
                        Button("Cancel", role: .cancel) { isEditing = false }
                            .keyboardShortcut(.cancelAction)
                        Button("Save") { if model.setProgression(text) { isEditing = false } }
                            .keyboardShortcut(.defaultAction)
                    }
                }
                .padding()
            }
        }
        if let suggestion = model.suggestion {
            suggested(suggestion)
        } else if model.chords.progression.isEmpty {
            Text("Type the song's chords to choose how to play each one and drill its changes.")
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
        if let key = model.key, !model.toCheckByEar.isEmpty {
            let outside = model.toCheckByEar.map(\.symbol).formatted(.list(type: .and))
            Text(
                "Check \(outside) by ear: outside \(key.everydayName). Songs borrow chords, and finding them can be wrong."
            )
        }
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
                Text(way.title).font(.headline)
                ChordDiagramView(voicing: way)
                Text(way.fretMarks).font(.callout.monospaced())
                Text(difficulty).font(.caption.bold())
                Text(way.note).font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 150, alignment: .leading)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        isChosen ? Color.accentColor : .secondary.opacity(0.3),
                        lineWidth: isChosen ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "\(chord.symbol), \(way.title): \(way.note) \(way.fretMarks), \(difficulty)"
        )
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// The song's changes, slowest first, and the one-minute drill.
private struct ChangesTab: View {
    @Bindable var model: ChordStepModel
    @State private var count = 0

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
        guard let score = model.scores[change.id] else { return "Not drilled yet" }
        return "Last \(score.last), best \(score.best)"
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
        HStack(spacing: 24) {
            if let first = model.chords.voicing(for: change.from) {
                box(change.from, first)
            }
            Image(systemName: "arrow.right").accessibilityHidden(true)
            if let second = model.chords.voicing(for: change.to) {
                box(change.to, second)
            }
            Button("Hear the Change") { model.hear(change) }
        }
        switch model.drill {
        case .none, .chosen(_, .ready):
            Button("Start the Minute") { model.startDrill() }
        case .chosen(_, .running), .chosen(_, .held):
            TimelineView(.periodic(from: .now, by: 0.2)) { context in
                let left = model.drill.remaining(at: context.date) ?? 0
                Text("\(max(0, Int(left.rounded(.up)))) s")
                    .font(.system(size: 48, weight: .semibold).monospacedDigit())
                    .onChange(of: context.date) { _, date in model.tick(date) }
            }
            if case .chosen(_, .held) = model.drill {
                Text("Held while the session is paused.")
            } else {
                Text("Change back and forth. Count each clean change.")
            }
        case .chosen(_, .counting):
            Text("Time. How many clean changes?").font(.headline)
            HStack {
                PlusMinus(
                    "Clean changes", value: $count, in: 0...300,
                    names: .init(fewer: "Fewer Clean Changes", more: "More Clean Changes"),
                    text: count == 1 ? "1 clean change" : "\(count) clean changes")
                Button("Save") { model.saveDrill(count) }
                    .keyboardShortcut(.defaultAction)
            }
        case .chosen(_, .saved(let saved)):
            Text("Saved \(saved). \(scoreText(change)).")
            Button("Another Minute") { model.startDrill() }
        }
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
    let model: ChordStepModel? =
        if let journal = library.journal, let person = library.person {
            ChordStepModel(
                journal: journal, problems: library.problems, person: person, source: source,
                silent: true)
        } else {
            nil
        }
    if let model { setUp(model) }
    return Group {
        if let model { ChordChangesView(model: model) }
    }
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

#Preview("A chord it doesn't know") {
    chordStepPreview(.song(PreviewLibrary.typicalSong)) { model in
        model.setProgression("G D H C")
    }
}

#Preview("Two chords, choosing shapes, dark") {
    chordStepPreview(.pair(.gToC))
        .preferredColorScheme(.dark)
}
