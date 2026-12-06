import Practice
import SwiftUI
import Theory

/// Today's drills: the warm-up, a scale (the next on the path, or one the
/// person chooses) and chord changes (the song's, or two chords they
/// choose). Each is on or off; the scale and the changes say which.
struct DrillRows: View {
    @Bindable var model: TodayModel
    @State private var isChoosingScale = false
    @State private var isChoosingChords = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            toggle(.warmUp, "Warm-up", detail: WarmUp.exercise(on: .now).title)
            HStack {
                toggle(.scale, "Scale", detail: scaleDetail)
                Button("Choose Scale…") { isChoosingScale = true }
                    .fixedSize()
                    .sheet(isPresented: $isChoosingScale) {
                        ScaleChooser(initial: chosenScale, pathTitle: pathTitle) { drill in
                            if let drill { model.choose(drill) }
                            isChoosingScale = false
                        }
                    }
            }
            HStack {
                toggle(.changes, "Chord changes", detail: changesDetail)
                Button("Choose Changes…") { isChoosingChords = true }
                    .fixedSize()
                    .sheet(isPresented: $isChoosingChords) {
                        TwoChordsChooser(
                            initial: chosenPair, hasSong: model.songPath != nil, done: chose)
                    }
            }
        }
    }

    /// A choice from the chord changes sheet, or nil when cancelled.
    private func chose(_ drill: Drill?) {
        if let drill { model.choose(drill) }
        isChoosingChords = false
    }

    /// A drill's switch. Turning on chord changes without a song asks for
    /// two chords.
    private func toggle(_ slot: Drill.Slot, _ title: String, detail: String) -> some View {
        Toggle(
            isOn: Binding(
                get: { model.focus.drill(slot) != nil },
                set: { isOn in
                    if isOn, slot == .changes, model.songPath == nil {
                        isChoosingChords = true
                    } else {
                        model.setDrill(slot, on: isOn)
                    }
                })
        ) {
            Text(title)
            Text(detail)
        }
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chosenScale: ScaleStep? {
        if case .scale(.chosen(let step)) = model.focus.drill(.scale) { step } else { nil }
    }

    private var chosenPair: ChordChange? {
        if case .changes(.pair(let change)) = model.focus.drill(.changes) { change } else { nil }
    }

    private var pathTitle: String {
        model.pathScale.map { "Next on My Path (\($0.title))" } ?? "Next on My Path"
    }

    private var scaleDetail: String {
        if let chosenScale { return chosenScale.title }
        return model.pathScale.map { "Next on your path: \($0.title)" } ?? "Your scale path"
    }

    private var changesDetail: String {
        if let chosenPair { return "\(chosenPair.from.symbol) to \(chosenPair.to.symbol)" }
        return model.songPath == nil ? "Two chords you choose" : "The song's chords"
    }
}

/// Choosing a scale: its key, type and position, named as it will be, or
/// the next one on the path.
struct ScaleChooser: View {
    /// The path's next scale, as its button says it.
    let pathTitle: String
    /// The scale drill chosen, or nil when cancelled.
    let done: (Drill?) -> Void
    @State private var key: Int
    @State private var type: ScaleType
    @State private var position: ScalePosition

    init(initial: ScaleStep?, pathTitle: String, done: @escaping (Drill?) -> Void) {
        self.pathTitle = pathTitle
        self.done = done
        _key = State(initialValue: initial?.scale.key.value ?? 9)
        _type = State(initialValue: initial?.scale.type ?? .minorPentatonic)
        _position = State(initialValue: initial?.position ?? .number(1))
    }

    private static let keys = [
        "C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B",
    ]

    private var step: ScaleStep { ScaleStep(Scale(key: PitchClass(key), type: type), position) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Scale").font(.headline)
            // Every choice in sight: segments and radio buttons, not pop-up
            // menus, which assistive apps can't press.
            Form {
                Picker("Key", selection: $key) {
                    ForEach(0..<12, id: \.self) { Text(Self.keys[$0]).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("Key")
                Picker("Type", selection: $type) {
                    // The modes join this list with their designed section (docs/design.md,
                    // round 8); until then it offers the scales it always has.
                    ForEach(ScaleType.allCases.filter { $0.mode == nil }, id: \.self) { type in
                        Text(type.name.prefix(1).uppercased() + type.name.dropFirst()).tag(type)
                    }
                }
                .pickerStyle(.radioGroup)
                .accessibilityIdentifier("Type")
                Picker("Position", selection: $position) {
                    Text("Open").tag(ScalePosition.open)
                    ForEach(1...5, id: \.self) { Text("\($0)").tag(ScalePosition.number($0)) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("Position")
            }
            Text(step.title).foregroundStyle(.secondary)
            Button(pathTitle) { done(.scale(.nextOnPath)) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { done(nil) }
                    .keyboardShortcut(.cancelAction)
                Button("Choose") { done(.scale(.chosen(step))) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 580)
    }
}

/// Choosing two chords to change between, or the song's own changes.
struct TwoChordsChooser: View {
    /// Whether there is a song whose changes could be drilled instead.
    let hasSong: Bool
    /// The changes drill chosen, or nil when cancelled.
    let done: (Drill?) -> Void
    @State private var from: String
    @State private var to: String

    init(initial: ChordChange?, hasSong: Bool, done: @escaping (Drill?) -> Void) {
        self.hasSong = hasSong
        self.done = done
        _from = State(initialValue: initial?.from.symbol ?? "G")
        _to = State(initialValue: initial?.to.symbol ?? "D")
    }

    /// The chords a beginner changes between: the open majors and minors,
    /// their sevenths, and F. A song's other chords come with its changes.
    static let chords = [
        "C", "A", "G", "E", "D", "Am", "Em", "Dm", "E7", "A7", "D7", "G7", "F",
    ]

    private var change: ChordChange? {
        guard from != to, let first = Chord(symbol: from), let second = Chord(symbol: to) else {
            return nil
        }
        return ChordChange(from: first, to: second)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose Chord Changes").font(.headline)
            HStack(alignment: .top, spacing: 32) {
                column("From", selection: $from)
                column("To", selection: $to)
            }
            Text(
                change.map { "A minute changing \($0.from.symbol) to \($0.to.symbol) and back." }
                    ?? "Choose two different chords."
            )
            .foregroundStyle(.secondary)
            if hasSong {
                Button("The Song's Changes") { done(.changes(.fromSong)) }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { done(nil) }
                    .keyboardShortcut(.cancelAction)
                Button("Choose") { done(change.map { .changes(.pair($0)) }) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(change == nil)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    /// One chord of the two, as a column of radio buttons.
    private func column(_ title: String, selection: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            Picker(title, selection: selection) {
                ForEach(Self.chords, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .accessibilityIdentifier(title)
        }
    }
}
