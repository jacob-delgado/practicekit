import AudioEngine
import Controllers
import Journal
import Library
import SwiftUI

/// Play: the guitar through the rig, drawn as hardware (docs/design.md,
/// *Play*): the pedalboard, the amp over its cabinet, rigs A to D, and
/// where the sound comes from. Free play is playing, not practice.
struct PlayView: View {
    @Bindable var model: PlayModel
    @Bindable var along: PlayAlongModel
    let looper: LooperModel
    let person: Person?
    /// The library's songs that can play, for playing along with one.
    let songs: [Song]
    /// Opens a song with its guitar part off.
    let playSong: (Song) -> Void
    /// Asks for songs to import, when there are none to play along with.
    let importSongs: () -> Void
    /// Goes to Today to start a session.
    let startSession: () -> Void
    @AppStorage("rigControlsAsSliders", store: AppSettings.store) private var asSlider = false
    @Environment(PedalsModel.self) private var pedals: PedalsModel?
    @State private var showsPedals = false

    private static let finishes: [String: (Color, Color)] = [
        "GATE": (
            Color(red: 0.36, green: 0.42, blue: 0.49), Color(red: 0.24, green: 0.29, blue: 0.35)
        ),
        "DRIVE": (
            Color(red: 0.24, green: 0.56, blue: 0.35), Color(red: 0.14, green: 0.38, blue: 0.23)
        ),
        "ECHO": (
            Color(red: 0.24, green: 0.41, blue: 0.69), Color(red: 0.14, green: 0.27, blue: 0.49)
        ),
        "ROOM": (
            Color(red: 0.46, green: 0.33, blue: 0.66), Color(red: 0.31, green: 0.20, blue: 0.47)
        ),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(title: "Play") {
                    Picker("Rig", selection: $model.slot) {
                        ForEach(0..<4, id: \.self) { slot in
                            Text("\(PlayModel.slotNames[slot]): \(model.rigs[slot].name)").tag(slot)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                controls
                // The rig first, the sound itself; what to play along
                // with after it, where it had pushed the rig to the end.
                rig
                PlayAlongView(
                    model: along, songs: songs, playSong: playSong, importSongs: importSongs)
                LooperView(model: looper, starting: { along.choice = .nothing })
                    .onChange(of: along.choice) { if along.choice != .nothing { looper.stop() } }
            }
            .padding(24)
        }
        .navigationTitle("Play")
        // The rig keeps sounding when Play is left, so a song or a session
        // can be played through it; the bar shows it, with Stop.
        .onAppear { if !model.isPlaying { model.load(for: person) } }

    }

    /// The pedals, what each does, the amp and its cabinet, with the
    /// switch that draws their knobs as sliders above them.
    private var rig: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Rig").font(.headline)
                Spacer()
                Toggle("Show knobs as sliders", isOn: $asSlider)
            }
            .frame(maxWidth: 640)
            board.disabled(model.passesThrough).opacity(model.passesThrough ? 0.45 : 1)
            // In words a beginner knows, where the pedals' names alone
            // said nothing to one.
            Text(
                "Gate quiets hum between notes. Drive adds grit, like an amp turned up loud. Echo repeats each note, fading. Room adds the sound of a room around you."
            )
            .font(.callout)
            .frame(maxWidth: 640, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            AmpView(rig: $model.rig, isOn: model.isPlaying)
                .frame(maxWidth: 480)
                .disabled(model.passesThrough)
                .opacity(model.passesThrough ? 0.45 : 1)
            HStack(spacing: 18) {
                Picker("Cabinet", selection: $model.rig.cabinet) {
                    Text("Open 1×12").tag(Rig.Cabinet.open1x12)
                    Text("Closed 4×12").tag(Rig.Cabinet.closed4x12)
                    Text("No Cabinet").tag(Rig.Cabinet.direct)
                }
                .pickerStyle(.radioGroup)
                Knob(label: "Guitar Volume", value: $model.rig.guitarVolume)
            }
        }
    }

    /// Two rows, so they fit a 13-inch laptop's window: playing and the
    /// level, then where the sound comes from.
    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                playButton
                // Named on screen, where a bare bar said nothing.
                HStack(spacing: 6) {
                    Text("Guitar in").accessibilityHidden(true)
                    ProgressView(value: Double(model.level))
                        .frame(width: 120)
                        .tint(model.level > 0.9 ? .yellow : .green)
                        .accessibilityLabel("Guitar input level")
                }
                // The same assignments as Settings › Pedals, here where the
                // pedals are played. In this row, not the next: beside
                // "Sound comes from" and Sliders it made Play wider than the
                // smallest window on a 1x screen.
                if let pedals {
                    Button("Pedals…") { showsPedals = true }
                        .sheet(isPresented: $showsPedals) {
                            PedalsSheet(model: pedals)
                                .onAppear { pedals.start() }
                                .onDisappear { pedals.cancelLearning() }
                        }
                }
                notice
            }
            // Under the button that stopped the playing, where the eye is,
            // not at the foot of the page past the amp.
            played
            Picker("Sound comes from", selection: $model.passesThrough) {
                Text("PracticeKit's Rig").tag(false)
                Text("My Pedal's Sound").tag(true)
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()
            .fixedSize()
        }
    }

    private var playButton: some View {
        // One verb, flipped, for what a guitarist switches: the amp, or
        // with the pedal's own sound, the sound.
        Button(model.toggleTitle, systemImage: model.isPlaying ? "stop.fill" : "guitars") {
            model.toggle()
        }
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.space, modifiers: [])
    }

    /// What the last stretch of playing counted as, and the choice to count
    /// it as practice or start today's session.
    @ViewBuilder
    private var played: some View {
        if let play = model.lastPlay {
            VStack(alignment: .leading, spacing: 8) {
                Text(
                    "You played for \(Self.describe(play.seconds)): logged as playing, not practice."
                )
                .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Count This as Practice") { model.countLastPlayAsPractice() }
                    Button("Start Today's Session", action: startSession)
                }
            }
        } else if model.countedLastPlay {
            Label("Counted as practice.", systemImage: "checkmark.circle")
        } else {
            Text("Time here isn't logged as practice unless you count it when you stop.")
                .font(.caption)
        }
    }

    /// "under a minute", "1 minute", "12 minutes".
    static func describe(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60).rounded(.down))
        switch minutes {
        case 0: return "under a minute"
        case 1: return "1 minute"
        default: return "\(minutes) minutes"
        }
    }

    @ViewBuilder
    private var notice: some View {
        if case .unavailable(let problem) = model.state {
            InputProblemView(problem: problem, turnOn: model.toggleTitle)
        } else if model.needsHeadphones {
            Label(
                "Use headphones: the Mac's microphone would hear its own speakers.",
                systemImage: "headphones"
            )
            .font(.caption)
        }
    }

    private var board: some View {
        // Pedals wrap onto a second row on a small window.
        FlowLayout(spacing: 12) {
            PedalView(
                name: "GATE", finish: Self.finishes["GATE"] ?? (.gray, .gray),
                isOn: $model.rig.gate.isOn,
                knobs: [("Threshold", $model.rig.gate.threshold)])
            PedalView(
                name: "DRIVE", finish: Self.finishes["DRIVE"] ?? (.gray, .gray),
                isOn: $model.rig.drive.isOn,
                knobs: [
                    ("Drive", $model.rig.drive.drive), ("Tone", $model.rig.drive.tone),
                    ("Level", $model.rig.drive.level),
                ])
            PedalView(
                name: "ECHO", finish: Self.finishes["ECHO"] ?? (.gray, .gray),
                isOn: $model.rig.echo.isOn,
                knobs: [
                    ("Time", $model.rig.echo.time), ("Repeats", $model.rig.echo.feedback),
                    ("Mix", $model.rig.echo.mix),
                ])
            PedalView(
                name: "ROOM", finish: Self.finishes["ROOM"] ?? (.gray, .gray),
                isOn: $model.rig.room.isOn,
                knobs: [("Size", $model.rig.room.size), ("Mix", $model.rig.room.mix)])
        }
        .padding(14)
        .background(Color(white: 0.2), in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pedalboard")
    }
}

/// What each pedal does, from Play's Pedals…: the same assignments as
/// Settings › Pedals, titled as every sheet is.
private struct PedalsSheet: View {
    let model: PedalsModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Pedals").sheetTitleStyle()
                .padding([.top, .horizontal], TempoSheet.formInset)
            Form { PedalAssignments(model: model) }
                .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 560, height: 560)
    }
}

/// Play for a preview: the rig silent and off any input, with `setUp`
/// done.
@MainActor
private func playPreview(setUp: (PlayModel) -> Void = { _ in }) -> some View {
    let library = PreviewLibrary.practiced()
    let play = PlayModel(journal: library.journal, problems: library.problems, offline: true)
    setUp(play)
    return PlayView(
        model: play, along: PlayAlongModel(offline: true),
        looper: LooperModel(play: play, offline: true), person: library.person,
        songs: PreviewLibrary.playableSongs, playSong: { _ in }, importSongs: {},
        startSession: {}
    )
    .frame(width: 960, height: 760)
}

#Preview("Rig A, stopped") {
    playPreview()
}

#Preview("Playing through Rig B") {
    playPreview { play in
        play.slot = 1
        play.toggle()
    }
}

#Preview("My pedal's sound") {
    playPreview { $0.passesThrough = true }
}

#Preview("Rig A, stopped, dark") {
    playPreview()
        .preferredColorScheme(.dark)
}

// The sheet without Play's onAppear, which starts listening for MIDI: a
// preview needs no device.
#Preview("Pedals, a page turner assigned") {
    var map = ControllerMap()
    map.map(KeyTrigger(keyCode: 121, name: "Page Down"), to: .clean)
    return PedalsSheet(model: PedalsModel.preview(map))
}
