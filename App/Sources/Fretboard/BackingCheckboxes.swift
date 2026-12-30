import AudioEngine
import SwiftUI
import Theory

/// What plays under a scale, as checkboxes: a mode's backing chords, a
/// slash chord among them said in words, and a drone on home. The scale
/// step's Hear It and Theory's mode panel share it, so both say and do
/// the same.
struct BackingCheckboxes: View {
    let hearable: Hearable
    /// Home as the scale writes it: "G".
    let home: String
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !hearable.backing.isEmpty {
                Toggle(
                    "Backing chords: \(chordsSaid)",
                    isOn: toggle(\.hasChords) { $0.togglingChords() }
                )
                .accessibilityLabel(
                    "Backing chords: "
                        + hearable.backing.map { Spelling.spoken(chord: $0.chord, as: $0.symbol) }
                        .joined(separator: ", ")
                )
                .help("Loops until you stop it, with its own click")
                // A slash chord said in words, which a beginner can't read.
                if let slash = hearable.backing.lazy.compactMap(\.slashExplained).first {
                    // Under the checkbox's words, as a checkbox's
                    // description sits.
                    Text(slash + ".").font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 22)
                }
            }
            Toggle(
                "A steady \(homeSaid) (a drone)", isOn: toggle(\.soundsDrone) { $0.togglingDrone() }
            )
            .help("A held \(Spelling.played(home)) under whatever you play, and under the click")
        }
        .toggleStyle(.checkbox)
    }

    /// The backing chords in order, one written on a letter with no fret
    /// of its own saying where it's played ("E♯dim (played as Fdim) –
    /// F♯/E♯"); a slash chord is said in words under the checkbox.
    private var chordsSaid: String {
        hearable.backing.map { $0.slashExplained == nil ? $0.explained : $0.symbol }
            .joined(separator: " – ")
    }

    /// Home, where it's played after it when it has no fret of its own:
    /// "E♯, played as F", as a gloss in parentheses would sit beside the
    /// checkbox's own "(a drone)".
    private var homeSaid: String {
        Spelling.playedAs(home).map { "\(home), played as \($0)" } ?? home
    }

    private func toggle(
        _ isOn: KeyPath<StepSound, Bool>, _ next: @escaping (StepSound) -> StepSound
    )
        -> Binding<Bool>
    {
        Binding(
            get: { listener.sound[keyPath: isOn] },
            set: { _ in listener.play(next(listener.sound), of: hearable, click: metronome) })
    }
}

#Preview("G Mixolydian: chords, the slash chord, a drone") {
    let listener = ScaleListener(offline: true, pitchOfA: { .standard })
    let metronome = MetronomeModel(offline: true)
    let scale = Scale(key: PitchClass(7), type: .mixolydian)
    listener.play(.chords(drone: true), of: Hearable(scale), click: metronome)
    return BackingCheckboxes(hearable: Hearable(scale), home: "G")
        .environment(listener)
        .environment(metronome)
        .frame(width: 360, alignment: .leading)
        .padding()
}

#Preview("A minor pentatonic: a drone alone") {
    BackingCheckboxes(
        hearable: Hearable(Scale(key: PitchClass(9), type: .minorPentatonic)), home: "A"
    )
    .environment(ScaleListener(offline: true, pitchOfA: { .standard }))
    .environment(MetronomeModel(offline: true))
    .frame(width: 360, alignment: .leading)
    .padding()
}
