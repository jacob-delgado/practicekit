import AudioEngine
import Practice
import SwiftUI
import Theory

/// The mode shown (docs/design.md, *Theory and cards*): what it is and how
/// it reaches its parent key, its place on the ladder from bright to dark,
/// its chords with the one that gives it away, its sounds, and practicing
/// it in Today.
struct ModePanel: View {
    @Bindable var model: LearnModel
    /// Sets Today's scale to this one and opens Today.
    let practice: (Drill) -> Void
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome

    private var modal: ModalScale { model.modal }
    private var hearable: Hearable { Hearable(modal) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Its feel beside the name, or under it on a narrow panel.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    title; feel
                }
                VStack(alignment: .leading, spacing: 2) {
                    title.fixedSize(horizontal: false, vertical: true)
                    feel
                }
            }
            Text(what).fixedSize(horizontal: false, vertical: true)
            if let respelling = ModeGuide.respelling(of: modal) { Text(respelling) }
            Ladder(modal: modal) { model.chooseMode($0) }
            Text(ModeGuide.darkerStep(of: modal)).fixedSize(horizontal: false, vertical: true)
            chords
            if let giveaway = ModeGuide.giveaway(of: modal) {
                Text(giveaway).fixedSize(horizontal: false, vertical: true)
            }
            // Checkboxes, which say what plays, above the buttons that play
            // the scale over it.
            VStack(alignment: .leading, spacing: 6) { backing }
                .toggleStyle(.checkbox)
            ViewThatFits(in: .horizontal) {
                HStack { hearing }.fixedSize()
                VStack(alignment: .leading) { hearing }
            }
            if let problem = listener.problem { TintedIconLabel.problem(problem) }
            practiceRow
        }
        .modifier(SharesTheClick(listener: listener, metronome: metronome))
        // Another mode stops the sound, unless a lesson just started its own.
        .onChange(of: modal.name) {
            if listener.scale != hearable { listener.play(.silent, of: hearable, click: metronome) }
        }
    }

    /// What it is, then how it reaches its parent key's notes.
    private var what: String {
        let summary = ModeGuide.summary(of: modal.mode)
        let bridge = ModeGuide.bridge(of: modal) ?? "The notes of \(modal.parent.name)."
        return "\(summary) \(bridge)"
    }

    private var title: some View {
        Text(modal.name).font(.system(.title, design: .serif, weight: .bold))
    }

    private var feel: some View {
        Text(ModeGuide.feel(of: modal.mode)).font(.title3)
    }

    private var chordsAs: some View {
        Picker("Chords as", selection: $model.sevenths) {
            Text("Triads").tag(false)
            Text("Sevenths").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    private var chords: some View {
        let giveaway = ModeGuide.backing(home: modal.home, mode: modal.mode).dropFirst().first
            .map { $0.chord.root }
        return VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Its chords").font(.headline).fixedSize()
                    Spacer()
                    chordsAs
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Its chords").font(.headline)
                    chordsAs
                }
            }
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(minimum: 52)), count: 4), spacing: 8
            ) {
                ForEach(modal.chords(sevenths: model.sevenths), id: \.numeral) { chord in
                    let givesAway = !modal.mode.isYardstick && chord.chord.root == giveaway
                    Button {
                        model.play(chord: chord.chord)
                    } label: {
                        VStack(spacing: 0) {
                            Text(chord.numeral).font(.caption)
                            HStack(spacing: 3) {
                                Text(chord.name).fontWeight(.semibold)
                                if givesAway {
                                    Image(systemName: "diamond.fill").font(.caption2)
                                        .foregroundStyle(.purple).accessibilityHidden(true)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityLabel(
                        Spelling.spoken(
                            "\(chord.numeral): \(chord.name)"
                                + (givesAway
                                    ? ", the chord the backing plays to bring out \(modal.mode.name)"
                                    : "")))
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Spelling.spoken("Chords in \(modal.name)"))
        }
    }

    /// What plays under the scale: its backing chords, and a drone.
    @ViewBuilder
    private var backing: some View {
        if !hearable.backing.isEmpty {
            Toggle(
                "Backing chords: \(hearable.backing.map(\.symbol).joined(separator: " – "))",
                isOn: toggle(\.hasChords) { $0.togglingChords() }
            )
            .help("Loops until you stop it, with its own click")
            // A slash chord said in words, which a beginner can't read.
            if let slash = hearable.backing.first(where: { $0.symbol.contains("/") }) {
                Text(slash.explained + ".").font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        Toggle(
            "A steady \(modal.notes[0]) (a drone)",
            isOn: toggle(\.soundsDrone) { $0.togglingDrone() })
    }

    /// The scale played over what plays, and against its yardstick.
    @ViewBuilder
    private var hearing: some View {
        let hearing = listener.sound == .alone(yardstick: false)
        // What it plays over, as it stops the backing chords for a drone.
        Button(
            hearing ? "Stop the Scale" : "Hear the Scale over a Drone",
            systemImage: hearing ? "stop.fill" : "play.fill"
        ) {
            change(to: hearing ? .silent : .alone(yardstick: false))
        }
        if let yardstick = hearable.yardstick {
            let comparing = listener.sound == .comparison
            Button(comparing ? "Stop the Comparison" : "Compare with \(yardstick.name.titleCased)")
            {
                change(to: listener.sound.togglingComparison())
            }
            .help("\(yardstick.name), then \(modal.name), over a steady \(modal.notes[0])")
        }
    }

    @ViewBuilder
    private var practiceRow: some View {
        if let type = modal.mode.scaleType {
            let scale = Scale(key: modal.home, type: type)
            VStack(alignment: .leading, spacing: 4) {
                if !modal.mode.isYardstick, let advice = model.modesAdvice {
                    Text(advice).fixedSize(horizontal: false, vertical: true)
                }
                Button("Practice \(scale.name.titleCased) in Today") {
                    practice(.scale(.chosen(ScalePath.step(practicing: scale))))
                }
                .fixedSize()
                if let place = ScalePath.place(of: modal) {
                    Text(place).fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            Text("Locrian is for understanding; it isn't one of the scales to drill.")
        }
    }

    private func change(to next: StepSound) {
        listener.play(next, of: hearable, click: metronome)
    }

    private func toggle(
        _ isOn: KeyPath<StepSound, Bool>, _ next: @escaping (StepSound) -> StepSound
    )
        -> Binding<Bool>
    {
        Binding(
            get: { listener.sound[keyPath: isOn] }, set: { _ in change(to: next(listener.sound)) })
    }
}

/// The seven modes on one home, brightest to darkest, each step lowering
/// one note. Home stays and one note moves.
private struct Ladder: View {
    let modal: ModalScale
    let choose: (Mode) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Each step's label is the note it lowers, which isn't the
            // note that makes that mode: Dorian's step lowers the 3.
            Text("Home: \(modal.notes[0]). Brighter to darker; the note each step lowers:")
                .fixedSize(horizontal: false, vertical: true)
            // Equal columns, all seven in a row where they fit, and rows
            // read left to right where they don't: brighter to darker at
            // any width.
            ColumnsLayout(minimumWidth: 66, spacing: 5) { rungs }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Brighter to darker")
    }

    private var rungs: some View {
        ForEach(Mode.allCases, id: \.self) { mode in
            let isShown = mode == modal.mode
            Button {
                choose(mode)
            } label: {
                VStack(spacing: 0) {
                    Text(mode.name).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.75)
                    Text(ModeGuide.feel(of: mode)).font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(ModeGuide.ladderLabel(mode)).font(.caption).fontWeight(.semibold)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 4).padding(.vertical, 4)
                // Each rung its column's width and its row's height.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // A selected row's colors, which keep white text readable
                // in Dark Mode, where the accent is too light for it.
                .background(
                    isShown
                        ? AnyShapeStyle(Color(nsColor: .selectedContentBackgroundColor))
                        : AnyShapeStyle(.clear),
                    in: .rect(cornerRadius: 8)
                )
                .foregroundStyle(
                    isShown
                        ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor))
                        : AnyShapeStyle(.primary)
                )
                .overlay { RoundedRectangle(cornerRadius: 8).stroke(.quaternary) }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Spelling.spoken(rungName(mode)))
            .accessibilityAddTraits(isShown ? .isSelected : [])
        }
    }

    /// "G Mixolydian, bluesy major. One step darker than G Ionian: F♯
    /// becomes F.": all a rung shows, said as a sentence.
    private func rungName(_ mode: Mode) -> String {
        let scale = ModalScale(home: modal.home, mode: mode)
        return "\(scale.name), \(ModeGuide.feel(of: mode)). \(ModeGuide.darkerStep(of: scale))"
    }
}

/// The mode panel, `width` wide, showing `mode` on `home`, with `sound`
/// already playing, silently.
@MainActor
private func modePanelPreview(
    home: Int = 7, _ mode: Mode, sevenths: Bool = false, playing sound: StepSound = .silent,
    width: CGFloat = 520
) -> some View {
    let model = LearnModel.preview()
    model.show(.modes)
    model.chooseFamily(Key(PitchClass(home)))
    model.chooseMode(mode)
    model.sevenths = sevenths
    let listener = ScaleListener(offline: true)
    let metronome = MetronomeModel(offline: true)
    listener.play(sound, of: Hearable(model.modal), click: metronome)
    return ModePanel(model: model) { _ in }
        .environment(listener)
        .environment(metronome)
        .frame(width: width)
        .padding()
}

#Preview("G Mixolydian") {
    modePanelPreview(.mixolydian)
}

#Preview("G Mixolydian, dark") {
    modePanelPreview(.mixolydian)
        .preferredColorScheme(.dark)
}

#Preview("G Mixolydian, sevenths, backing chords playing") {
    modePanelPreview(.mixolydian, sevenths: true, playing: .chords(drone: false))
}

#Preview("G Mixolydian, a wide window's panel") {
    modePanelPreview(.mixolydian, width: 364)
}

// The page gives the panel no less beside the circle.
#Preview("G Mixolydian, at its narrowest") {
    modePanelPreview(.mixolydian, width: 220)
}

#Preview("G Ionian: the yardstick") {
    modePanelPreview(.ionian)
}

#Preview("C♯ Phrygian: a black key, respelled") {
    modePanelPreview(home: 1, .phrygian)
}

#Preview("B Locrian: not drilled") {
    modePanelPreview(home: 11, .locrian)
}
