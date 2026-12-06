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
            // In a row when they fit, else one under another: never cut off.
            ViewThatFits(in: .horizontal) {
                HStack { sounds }.fixedSize()
                VStack(alignment: .leading) { sounds }
            }
            .toggleStyle(.button)
            if let problem = listener.problem { Text(problem).foregroundStyle(.red) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        // One click at a time: starting the bar's stops a sound that clicks.
        .onChange(of: metronome.isRunning) { _, running in
            if running { listener.barClickStarted() }
        }
        .onChange(of: metronome.settings.tempoBPM) { _, tempo in listener.follow(tempoBPM: tempo) }
        .onDisappear { listener.stop() }
    }

    @ViewBuilder
    private var sounds: some View {
        Button(
            listener.sound == .comparison ? "Stop the Scale" : comparisonTitle,
            systemImage: listener.sound == .comparison ? "stop.fill" : "play.fill"
        ) {
            change(to: listener.sound.togglingComparison())
        }
        .help(comparisonHelp)
        if let chords {
            Toggle("Backing Chords: \(chords)", isOn: toggle(\.hasChords) { $0.togglingChords() })
                .help("Loops until you stop it, with its own click")
        }
        Toggle("Drone on \(home)", isOn: toggle(\.hasDrone) { $0.togglingDrone() })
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

    /// "G – F": the mode's backing loop.
    private var chords: String? {
        mode.map {
            ModeGuide.backing(home: $0.home, mode: $0.mode).map(\.symbol).joined(separator: " – ")
        }
    }

    private var comparisonTitle: String {
        "Hear " + Hearable(scale).heard.map(\.name.titleCased).joined(separator: ", Then ")
    }

    private var comparisonHelp: String {
        Hearable(scale).heard.map(\.name).joined(separator: ", then ")
            + ", up and down over a drone on \(home), at \(Int(metronome.settings.tempoBPM)) BPM with its own click"
    }

    private var advice: String {
        guard let mode else {
            return
                "Hear it up and down over a drone on \(home), then play it over the drone alone, ending each run on \(home)."
        }
        let notes = mode.changes.map(\.note).joined(separator: " and ")
        let homeChord = ModeGuide.backing(home: mode.home, mode: mode.mode).first?.symbol ?? home
        return
            "Loop the backing chords (\(chords ?? "")) and let \(notes) ring over the \(homeChord) chord: that is the sound of \(mode.mode.name). Then play the scale over them, landing on \(notes)."
    }
}

extension String {
    /// "G natural minor" → "G Natural Minor", for a button's title.
    fileprivate var titleCased: String {
        split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(
            separator: " ")
    }
}

#Preview("G Mixolydian") {
    HearIt(scale: Scale(key: PitchClass(7), type: .mixolydian))
        .environment(ScaleListener(offline: true))
        .environment(MetronomeModel(offline: true))
        .padding()
}
