import AudioEngine
import SwiftUI
import Theory

/// Hearing the scale step's scale (docs/design.md, *Scale*): after its
/// home's major or minor, a mode's changed note stands out; over its
/// backing chords, that note rings against home; a drone keeps home in
/// the ear for playing along.
struct HearIt: View {
    let scale: Scale
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome

    private var mode: ModalScale? { scale.type.mode.map { ModalScale(home: scale.key, mode: $0) } }
    private var home: String { scale.notes.first ?? "" }
    private var title: String { mode.map { "Hear what makes it \($0.mode.name)" } ?? "Hear it" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(advice)
            // Checkboxes, which say what plays, above the button that
            // plays the scale over it, as Theory's mode panel has them.
            VStack(alignment: .leading, spacing: 6) { backing }
                .toggleStyle(.checkbox)
            comparison
            if let problem = listener.problem { TintedIconLabel.problem(problem) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .modifier(SharesTheClick(listener: listener, metronome: metronome))
    }

    private var comparison: some View {
        Button(
            listener.sound == .comparison ? "Stop the Scale" : comparisonTitle,
            systemImage: listener.sound == .comparison ? "stop.fill" : "play.fill"
        ) {
            change(to: listener.sound.togglingComparison())
        }
        .help(comparisonHelp)
    }

    /// What plays under the scale: a mode's backing chords, and a drone.
    @ViewBuilder
    private var backing: some View {
        if let chords {
            Toggle("Backing chords: \(chords)", isOn: toggle(\.hasChords) { $0.togglingChords() })
                .help("Loops until you stop it, with its own click")
        }
        Toggle("A steady \(home) (a drone)", isOn: toggle(\.soundsDrone) { $0.togglingDrone() })
            .help("A held \(home) under whatever you play, and under the click")
    }

    private func change(to next: StepSound) {
        listener.play(next, of: Hearable(scale), click: metronome)
    }

    private func toggle(
        _ isOn: KeyPath<StepSound, Bool>, _ next: @escaping (StepSound) -> StepSound
    )
        -> Binding<Bool>
    {
        Binding(
            get: { listener.sound[keyPath: isOn] }, set: { _ in change(to: next(listener.sound)) })
    }

    /// "G – F/G": the mode's backing loop, as its switch names it.
    private var chords: String? {
        mode.map {
            ModeGuide.backing(home: $0.home, mode: $0.mode).map(\.symbol).joined(separator: " – ")
        }
    }

    /// "G – F/G, an F chord over G in the bass": the backing loop as the
    /// advice says it.
    private var chordsExplained: String {
        mode.map {
            ModeGuide.backing(home: $0.home, mode: $0.mode).map(\.explained)
                .joined(separator: " – ")
        } ?? ""
    }

    private var comparisonTitle: String {
        "Hear " + Hearable(scale).heard.map(\.name.titleCased).joined(separator: ", Then ")
    }

    private var comparisonHelp: String {
        Hearable(scale).heard.map(\.name).joined(separator: ", then ")
            + ", up and down over a steady \(home), at \(Int(metronome.settings.tempoBPM)) BPM with its own click"
    }

    private var advice: String {
        guard let mode else {
            return
                "Hear it up and down over a steady \(home), a drone, then play it over the drone alone, ending each run on \(home)."
        }
        let notes = mode.changes.map(\.note).joined(separator: " and ")
        let homeChord = ModeGuide.backing(home: mode.home, mode: mode.mode).first?.symbol ?? home
        return
            "Play the backing chords (\(chordsExplained)) and let \(notes) ring over the \(homeChord) chord: that is the sound of \(mode.mode.name). Then play the scale over them, landing on \(notes)."
    }
}

/// Hearing `scale` at `width`, the scale step's column, with `sound`
/// already playing, silently.
@MainActor
private func hearItPreview(
    _ scale: Scale, playing sound: StepSound = .silent, width: CGFloat = 600
) -> some View {
    let listener = ScaleListener(offline: true)
    let metronome = MetronomeModel(offline: true)
    listener.play(sound, of: Hearable(scale), click: metronome)
    return HearIt(scale: scale)
        .environment(listener)
        .environment(metronome)
        .frame(width: width, alignment: .leading)
        .padding()
}

#Preview("G Mixolydian, silent") {
    hearItPreview(Scale(key: PitchClass(7), type: .mixolydian))
}

#Preview("G Mixolydian, backing chords and drone on") {
    hearItPreview(Scale(key: PitchClass(7), type: .mixolydian), playing: .chords(drone: true))
}

#Preview("G Mixolydian, hearing it against G major") {
    hearItPreview(Scale(key: PitchClass(7), type: .mixolydian), playing: .comparison)
}

#Preview("A minor pentatonic: not a mode") {
    hearItPreview(Scale(key: PitchClass(9), type: .minorPentatonic))
}

#Preview("G Mixolydian, narrow: one under another") {
    hearItPreview(Scale(key: PitchClass(7), type: .mixolydian), width: 360)
}
