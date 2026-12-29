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
            BackingCheckboxes(hearable: Hearable(scale), home: home)
            ComparisonButton(scale: scale)
            if let problem = listener.problem { TintedIconLabel.problem(problem) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .modifier(SharesTheClick(listener: listener, metronome: metronome))
    }

    private var advice: String {
        guard let mode else {
            return
                "Hear it up and down over a steady \(home), a drone, then play it yourself over just the drone, ending each phrase on \(home)."
        }
        let notes = mode.changes.map(\.note).joined(separator: " and ")
        let homeChord = ModeGuide.backing(of: mode).first?.symbol ?? home
        return
            "Play the backing chords and let \(notes) ring over the \(homeChord) chord: that is the sound of \(mode.mode.name). Then play the scale over them: lean on \(notes) over the \(homeChord) chord; end each phrase on \(home)."
    }
}

/// "Hear G Major, Then G Mixolydian": a mode after its home's major or
/// minor, its changed note standing out, or a scale alone; Stop the Scale
/// while it plays.
struct ComparisonButton: View {
    let scale: Scale
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome

    var body: some View {
        let isPlaying = listener.sound == .comparison
        Button(
            isPlaying ? "Stop the Scale" : title, systemImage: isPlaying ? "stop.fill" : "play.fill"
        ) {
            listener.play(
                listener.sound.togglingComparison(), of: Hearable(scale), click: metronome)
        }
        .accessibilityLabel(Spelling.spoken(isPlaying ? "Stop the Scale" : title))
        .help(help)
    }

    private var title: String {
        "Hear " + Hearable(scale).heard.map(\.name.titleCased).joined(separator: ", Then ")
    }

    private var help: String {
        Hearable(scale).heard.map(\.name).joined(separator: ", then ")
            + ", up and down over a steady \(scale.notes.first ?? ""), at \(Int(metronome.settings.tempoBPM)) BPM with its own click"
    }
}

/// Hearing `scale` at `width`, the scale step's column, with `sound`
/// already playing, silently.
@MainActor
private func hearItPreview(
    _ scale: Scale, playing sound: StepSound = .silent, width: CGFloat = 600
) -> some View {
    let listener = ScaleListener(offline: true, pitchOfA: { .standard })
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
