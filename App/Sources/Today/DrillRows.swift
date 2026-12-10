import Practice
import SwiftUI
import Theory

/// Today's drills: the warm-up, a scale (the next on the path, or one the
/// person chooses) and chord changes (the song's, or two chords they
/// choose). Each is on or off; the scale and the changes say which.
struct DrillRows: View {
    @Bindable var model: TodayModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            toggle(.warmUp, "Warm-up", detail: WarmUp.exercise(on: .now).title)
            HStack {
                toggle(.scale, "Scale", detail: scaleDetail)
                Button("Choose Scale…") { model.isChoosingScale = true }
                    .fixedSize()
                    .sheet(isPresented: $model.isChoosingScale) {
                        ScaleChooser(
                            initial: chosenScale, pathTitle: pathTitle, songScale: model.songScale,
                            modesStillToDo: model.modesStillToDo
                        ) { drill in
                            if let drill { model.choose(drill) }
                            model.isChoosingScale = false
                        }
                    }
            }
            // Offered beside the path, never in its place.
            if let songScale = model.songScale, chosenScale?.scale != songScale.step.scale {
                VStack(alignment: .leading, spacing: 4) {
                    Button(songScale.offer) { model.choose(.scale(.chosen(songScale.step))) }
                        .help("Practice the scale of \(songScale.songName)'s key")
                        .accessibilityLabel(Spelling.spoken(songScale.offer))
                    // A mode is one click away here, so the advice is too,
                    // with what it says fits meanwhile one click away.
                    if let advice = songScale.beforeModes(stillToDo: model.modesStillToDo) {
                        Text(advice).fixedSize(horizontal: false, vertical: true)
                        if let pentatonic = songScale.pentatonic,
                            chosenScale?.scale != pentatonic.step.scale
                        {
                            Button(pentatonic.offer) {
                                model.choose(.scale(.chosen(pentatonic.step)))
                            }
                            .help("Practice the pentatonic that fits \(songScale.songName)")
                            .accessibilityLabel(Spelling.spoken(pentatonic.offer))
                        }
                    }
                }
                // Under the scale's name, as part of its row.
                .padding(.leading, 22)
            }
            HStack {
                toggle(.changes, "Chord changes", detail: changesDetail)
                Button("Choose Changes…") { model.isChoosingChords = true }
                    .fixedSize()
                    .sheet(isPresented: $model.isChoosingChords) {
                        TwoChordsChooser(
                            initial: chosenPair, hasSong: model.songPath != nil, done: chose)
                    }
            }
        }
    }

    /// A choice from the chord changes sheet, or nil when cancelled.
    private func chose(_ drill: Drill?) {
        if let drill { model.choose(drill) }
        model.isChoosingChords = false
    }

    /// A drill's switch. Turning on chord changes without a song asks for
    /// two chords.
    private func toggle(_ slot: Drill.Slot, _ title: String, detail: String) -> some View {
        Toggle(
            isOn: Binding(
                get: { model.focus.drill(slot) != nil },
                set: { isOn in model.setDrill(slot, on: isOn) })
        ) {
            Text(title)
            // Primary, not the gray a switch gives its description, which
            // fails the contrast audit at body size (App/CLAUDE.md).
            Text(detail).foregroundStyle(.primary)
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
        model.pathScale.map { "Next on Your Path (\($0.title))" } ?? "Next on Your Path"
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
    /// their sevenths, and the first barre chords, F, Bm and F♯m. A song's
    /// other chords come with its changes.
    static let chords = [
        "C", "A", "G", "E", "D", "Am", "Em", "Dm", "E7", "A7", "D7", "G7", "B7", "F", "Bm", "F♯m",
    ]

    /// The chords that make a change worth practicing with the From chord.
    private var partners: [String] {
        guard let first = Chord(symbol: from) else { return [] }
        return Self.chords.filter { Chord(symbol: $0).map(first.pairsWell) ?? false }
    }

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
                column("From", selection: $from, chords: Self.chords)
                column("To", selection: $to, chords: partners)
            }
            .onChange(of: from) {
                if !partners.contains(to), let first = partners.first { to = first }
            }
            Text(
                change.map { "A minute changing \($0.from.symbol) to \($0.to.symbol) and back." }
                    ?? "Choose two different chords."
            )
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
    private func column(
        _ title: String, selection: Binding<String>, chords: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            Picker(title, selection: selection) {
                ForEach(chords, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .accessibilityIdentifier(title)
        }
    }
}

#Preview("Nothing chosen") {
    DrillRows(model: TodayModel.preview(PreviewLibrary.empty()))
        .frame(width: 592)
        .padding()
}

#Preview("All three, from a song") {
    DrillRows(
        model: TodayModel.preview(
            PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong,
            drills: [.warmUp, .scale, .changes])
    )
    .frame(width: 592)
    .padding()
}

#Preview("All three, the song's scale offered") {
    let model = TodayModel.preview(
        PreviewLibrary.practiced(), song: PreviewLibrary.longTitleSong,
        drills: [.warmUp, .scale, .changes])
    model.songScale = SongScale(
        songName: PreviewLibrary.longTitleSong.name,
        confirmed: ModalScale(home: PitchClass(7), mode: .mixolydian), shift: .none)
    return DrillRows(model: model)
        .frame(width: 592)
        .padding()
}

#Preview("Drills only, two chords chosen") {
    let model = TodayModel.preview(PreviewLibrary.practiced(), drills: [.warmUp, .scale])
    if let change = previewChange("Am", "E") { model.choose(.changes(.pair(change))) }
    return DrillRows(model: model)
        .frame(width: 592)
        .padding()
}

#Preview("Choosing changes, with a song") {
    TwoChordsChooser(initial: nil, hasSong: true) { _ in }
}

#Preview("Choosing changes, no song") {
    TwoChordsChooser(initial: previewChange("Am", "E"), hasSong: false) { _ in }
}

#Preview("Choosing changes, Bm to F♯m") {
    TwoChordsChooser(initial: previewChange("Bm", "F♯m"), hasSong: false) { _ in }
}

/// The change from `from` to `to`, for a preview.
private func previewChange(_ from: String, _ to: String) -> ChordChange? {
    Chord(symbol: from).flatMap { first in
        Chord(symbol: to).map { ChordChange(from: first, to: $0) }
    }
}
