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
            // Beside what it says, the sound that shows it: major or minor,
            // then the mode.
            comparison
            Ladder(
                modal: modal, choose: { model.chooseMode($0) },
                playOrStop: { listener.playOrStop(hearable, click: metronome) })
            Text(ModeGuide.darkerStep(of: modal)).fixedSize(horizontal: false, vertical: true)
            chords
            if let giveaway = ModeGuide.giveaway(of: modal, sevenths: model.sevenths) {
                Text(giveaway).fixedSize(horizontal: false, vertical: true)
            }
            // Checkboxes, which say what plays, above the buttons that play
            // the scale over it.
            BackingCheckboxes(hearable: hearable, home: modal.notes[0])
            hearing
            if let problem = listener.problem { TintedIconLabel.problem(problem) }
            practiceRow
        }
        .modifier(SharesTheClick(listener: listener, metronome: metronome))
        // Another mode plays what was playing, so each step along the row
        // is heard, unless a lesson just started its own sound; a
        // comparison stops on major or minor, which have none.
        .onChange(of: modal.name) {
            guard listener.scale != hearable else { return }
            let next =
                hearable.yardstick == nil && listener.sound == .comparison
                ? .silent : listener.sound
            listener.play(next, of: hearable, click: metronome)
        }
    }

    /// What it is, then how it reaches its parent key's notes.
    private var what: String {
        let summary = ModeGuide.summary(of: modal.mode)
        let bridge = ModeGuide.bridge(of: modal) ?? "The notes of \(modal.parent.name)."
        return "\(summary) \(bridge)"
    }

    private var title: some View {
        Text(modal.name).paneTitleStyle()
    }

    private var feel: some View {
        Text(ModeGuide.feel(of: modal.mode)).font(.title3)
    }

    private var chords: some View {
        let giveaway = ModeGuide.giveawayChord(of: modal)
        return VStack(alignment: .leading, spacing: 8) {
            ChordsHeading(sevenths: $model.sevenths)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(minimum: 52)), count: 4), spacing: 8
            ) {
                ForEach(modal.chords(sevenths: model.sevenths), id: \.numeral) { chord in
                    let marked = giveaway?.chord.chord.root == chord.chord.root ? giveaway : nil
                    Button {
                        model.play(chord: chord.chord)
                    } label: {
                        VStack(spacing: 0) {
                            Text(chord.numeral).font(.caption)
                            HStack(spacing: 3) {
                                Text(chord.name).fontWeight(.semibold)
                                if marked != nil {
                                    Image(systemName: "diamond.fill").font(.caption2)
                                        .foregroundStyle(.purple).accessibilityHidden(true)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityLabel(chord.spoken + (marked.map(said) ?? ""))
                    .help(chord.help)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Spelling.spoken("Chords in \(modal.name)"))
        }
    }

    /// What VoiceOver hears after the chord the diamond marks: Locrian's
    /// diminished home, or the chord the backing plays to bring out the
    /// mode.
    private func said(_ giveaway: ModeGuide.Giveaway) -> String {
        giveaway.isHome
            ? ", home, diminished, which gives away \(modal.mode.name)"
            : ", the chord the backing plays to bring out \(modal.mode.name)"
    }

    /// The scale played over what plays.
    private var hearing: some View {
        let hearing = listener.sound == .alone(yardstick: false)
        // What it plays over, as it stops the backing chords for a drone.
        return Button(
            hearing ? "Stop the Scale" : "Hear the Scale over a Drone",
            systemImage: hearing ? "stop.fill" : "play.fill"
        ) {
            change(to: hearing ? .silent : .alone(yardstick: false))
        }
    }

    /// The scale against its yardstick, major or minor on the same home.
    @ViewBuilder
    private var comparison: some View {
        if let yardstick = hearable.yardstick {
            // Named as the scale step's and the lessons' are, so one
            // sound has one name wherever it plays.
            let comparing = listener.sound == .comparison
            let title = "Hear \(yardstick.name.titleCased), Then \(modal.name.titleCased)"
            Button {
                change(to: listener.sound.togglingComparison())
            } label: {
                Label(
                    comparing ? "Stop the Scale" : title,
                    systemImage: comparing ? "stop.fill" : "play.fill"
                )
                .lineLimit(nil)
            }
            // Wrapping onto a second line, as a narrow panel would
            // otherwise cut the title short.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(Spelling.spoken(comparing ? "Stop the Scale" : title))
            .help(
                "\(yardstick.name), then \(modal.name), over a steady \(Spelling.played(modal.notes[0]))"
            )
        }
    }

    @ViewBuilder
    private var practiceRow: some View {
        if let type = modal.mode.scaleType {
            let scale = Scale(key: modal.home, type: type)
            // Named as the panel writes it, G♯ Mixolydian under a G♯
            // Mixolydian title, and how Today writes it said under it.
            let title = "Practice \(modal.name.titleCased) in Today"
            VStack(alignment: .leading, spacing: 4) {
                if !modal.mode.isYardstick, let advice = model.modesAdvice {
                    Text(advice).fixedSize(horizontal: false, vertical: true)
                }
                Button(title) {
                    practice(
                        .scale(
                            .chosen(ScalePath.step(practicing: scale, passed: model.scalesPassed))))
                }
                .fixedSize()
                .accessibilityLabel(Spelling.spoken(title))
                if let written = ScalePath.writtenInToday(modal) {
                    Text(written).fixedSize(horizontal: false, vertical: true)
                }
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
}

/// "Its chords" over a key's or a mode's chord row, with the switch
/// between triads and sevenths beside it, or under it where the panel is
/// too narrow for both, and a line saying the tiles play. One switch for
/// the Keys and Modes views.
struct ChordsHeading: View {
    @Binding var sevenths: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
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
            // The tiles read as labels; say they play, as the neck's key
            // says of its notes, for a person who never rests on one.
            Text("Click a chord to hear it.").font(.callout).foregroundStyle(.secondary)
        }
    }

    private var chordsAs: some View {
        Picker("Chords as", selection: $sevenths) {
            Text("Triads").tag(false)
            Text("Sevenths").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }
}

/// The seven modes on one home, brightest to darkest, each step lowering
/// one note. Home stays and one note moves. One control, as a segmented
/// one is: a rung clicked gives it the keys, and ← and → step brighter or
/// darker; ↑, ↓, Home and End still scroll the page, and Space still plays
/// and stops.
private struct Ladder: View {
    let modal: ModalScale
    let choose: (Mode) -> Void
    /// Space's play and stop, done here: while the row has the keys,
    /// Space never reaches the Playback menu.
    let playOrStop: () -> Void

    @FocusState private var takesKeys: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(
                "\(ModeGuide.ladderHome(of: modal)) Brighter to darker, each with the notes that set it apart from major or minor:"
            )
            .fixedSize(horizontal: false, vertical: true)
            // Equal columns, all seven in a row where they fit, and rows
            // read left to right where they don't: brighter to darker at
            // any width. Wide enough for Dorian's "(raised 6th)" on one
            // line inside the padding.
            ColumnsLayout(minimumWidth: 68, spacing: 5, maximumColumns: Mode.allCases.count) {
                rungs
            }
            .focusable()
            // Focus shows as a table's does, in the shown rung's color,
            // not as a ring round the whole row.
            .focusEffectDisabled()
            .focused($takesKeys)
            .onKeyPress(keys: [.leftArrow, .rightArrow]) { step($0) }
            .onKeyPress(.space) {
                playOrStop()
                return .handled
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Brighter to darker")
    }

    private var rungs: some View {
        ForEach(ModeGuide.ladder(from: modal), id: \.mode) { scale in
            let mode = scale.mode
            let isShown = mode == modal.mode
            Button {
                choose(mode)
                takesKeys = true
            } label: {
                VStack(spacing: 0) {
                    Text(mode.name).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.75)
                    Text(ModeGuide.feel(of: mode)).font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(ModeGuide.ladderLabel(scale))
                        .font(.caption).fontWeight(.semibold)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 4).padding(.vertical, 4)
                // Each rung its column's width and its row's height.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // A selected row's colors, emphasized while the row has
                // the keys, as a table's are; they keep white text
                // readable in Dark Mode, where the accent is too light.
                .background(selection(isShown), in: .rect(cornerRadius: 8))
                .foregroundStyle(
                    isShown && takesKeys
                        ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor))
                        : AnyShapeStyle(.primary)
                )
                .overlay { RoundedRectangle(cornerRadius: 8).stroke(.quaternary) }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // The row is one stop on the way round the window.
            .focusable(false)
            .accessibilityLabel(ModeGuide.spokenRung(scale))
            // Its place in the row, as VoiceOver says a radio button's, so
            // the seven read as one choice.
            .accessibilityValue("\(mode.brightness + 1) of \(Mode.allCases.count)")
            .accessibilityAddTraits(isShown ? .isSelected : [])
            .help(ModeGuide.rungHelp(scale))
        }
    }

    private func selection(_ isShown: Bool) -> AnyShapeStyle {
        guard isShown else { return AnyShapeStyle(.clear) }
        return AnyShapeStyle(
            Color(
                nsColor: takesKeys
                    ? .selectedContentBackgroundColor : .unemphasizedSelectedContentBackgroundColor)
        )
    }

    /// Chooses the mode a step brighter (←) or darker (→), none past
    /// either end; with ⌘, ⌥ or ⌃ held the key is the app's.
    private func step(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .option, .control]) else {
            return .ignored
        }
        let modes = ModeGuide.ladder(from: modal).map(\.mode)
        guard let shown = modes.firstIndex(of: modal.mode) else { return .ignored }
        let next = press.key == .leftArrow ? max(shown - 1, 0) : min(shown + 1, modes.count - 1)
        if next != shown { choose(modes[next]) }
        return .handled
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
    model.showView(.modes)
    model.choose(Key(PitchClass(home)))
    model.chooseMode(mode)
    model.sevenths = sevenths
    let listener = ScaleListener(offline: true, pitchOfA: { .standard })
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

#Preview("B Locrian, sevenths") {
    modePanelPreview(home: 11, .locrian, sevenths: true)
}
