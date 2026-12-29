import AudioEngine
import Journal
import Library
import PracticeVocabulary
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
    /// The person practicing's preferences; a preview without them shows
    /// the defaults.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?
    @Environment(PedalsModel.self) private var pedals: PedalsModel?
    @State private var showsPedals = false

    var body: some View {
        ScrollViewReader { page in
            ScrollView { content(page) }
                // The bar's Amp Stopped, pressed on Play, which it opens:
                // back to the page's top, where the note under Turn Amp On
                // says why. Opening the page already open showed nothing.
                .onChange(of: model.whyAsked) { page.scrollTo(Self.topID, anchor: .top) }
        }
        .navigationTitle("Play")
        // The rig keeps sounding when Play is left, so a song or a session
        // can be played through it; the bar shows it, with Stop.
        .onAppear { if !model.isPlaying { model.load(for: person) } }
    }

    /// The page's top, its title, which the page scrolls back to.
    private static let topID = "Play's top"

    /// The page, which `page` scrolls.
    private func content(_ page: ScrollViewProxy) -> some View {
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
            .id(Self.topID)
            controls
            // The rig first, the sound itself; what to play along
            // with after it, where it had pushed the rig to the end.
            rig
            PlayAlongView(
                model: along, songs: songs, playSong: playSong, importSongs: importSongs)
            LooperView(
                model: looper, starting: { along.choice = .nothing },
                revealWhyItCantStart: {
                    page.scrollTo(LooperView.whyItCantStartID, anchor: .bottom)
                }
            )
            .onChange(of: along.choice) { if along.choice != .nothing { looper.stop() } }
        }
        .padding(24)
    }

    /// The pedals, what each does, the amp and its cabinet, with the
    /// switch that draws their knobs as sliders above them.
    private var rig: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Rig").font(.headline)
                Spacer()
                if let preferences {
                    Toggle(
                        "Show knobs as sliders",
                        isOn: Binding(
                            get: { preferences.rigControlsAsSliders },
                            set: { preferences.set(\.rigControlsAsSliders, to: $0) })
                    )
                    .disabled(!preferences.canChange)
                }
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
    /// level, then where the sound comes from. The guitar's input, where
    /// there's one to choose, goes beside the level where the window holds
    /// both, else under it: a person finds the jack the guitar is in by
    /// choosing one and watching the level move.
    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            BesideOrUnder(besideSpacing: 24, underSpacing: 12) {
                levelRow
                GuitarInputPicker()
            }
            // Under the row, not in it: beside the button, the meter and
            // Pedals… it had a sliver of the smallest window, a word to a
            // line, and squeezed "Guitar in" to a letter to a line.
            notice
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

    /// Playing, the level, and Pedals….
    private var levelRow: some View {
        HStack(spacing: 16) {
            playButton
            // Named on screen, where a bare bar said nothing.
            HStack(spacing: 6) {
                Text("Guitar in").fixedSize().accessibilityHidden(true)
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
        let headphones = Label(
            "Use headphones: the Mac's microphone would hear its own speakers.",
            systemImage: "headphones"
        )
        .font(.caption)
        if let problem = model.state.problem {
            // The headphones line under a problem too: after the devices
            // change, the Mac's own microphone and speakers can be left.
            VStack(alignment: .leading, spacing: 8) {
                InputProblemView(
                    problem: problem, turnOn: model.turnOn(by: model.toggleTitle),
                    focusesAsked: model.whyAsked)
                if model.needsHeadphones { headphones }
            }
        } else if model.needsHeadphones {
            headphones
        }
    }

    private var board: some View {
        // Pedals wrap onto a second row on a small window.
        FlowLayout(spacing: 12) {
            PedalView(
                name: "GATE", finish: .gate,
                isOn: $model.rig.gate.isOn,
                knobs: [("Threshold", $model.rig.gate.threshold)])
            PedalView(
                name: "DRIVE", finish: .drive,
                isOn: $model.rig.drive.isOn,
                knobs: [
                    ("Drive", $model.rig.drive.drive), ("Tone", $model.rig.drive.tone),
                    ("Level", $model.rig.drive.level),
                ])
            PedalView(
                name: "ECHO", finish: .echo,
                isOn: $model.rig.echo.isOn,
                knobs: [
                    ("Time", $model.rig.echo.time), ("Repeats", $model.rig.echo.feedback),
                    ("Mix", $model.rig.echo.mix),
                ])
            PedalView(
                name: "ROOM", finish: .room,
                isOn: $model.rig.room.isOn,
                knobs: [("Size", $model.rig.room.size), ("Mix", $model.rig.room.mix)])
        }
        .padding(14)
        .background(Color.pedalboard, in: .rect(cornerRadius: 12))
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

/// Play for a preview, `width` wide (472, the page at the smallest
/// window): the rig silent and off any input, in `state`, with `setUp`
/// done, its sound input `input`'s, or with none, none.
@MainActor
private func playPreview(
    width: CGFloat = 960, state: PlayModel.State = .stopped, input: MacInput? = nil,
    setUp: (PlayModel) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.practiced()
    let play = PlayModel(
        journal: library.journal, problems: library.problems, offline: true, state: state)
    setUp(play)
    return PlayView(
        model: play, along: PlayAlongModel(offline: true, pitchOfA: { .standard }),
        looper: LooperModel(play: play, offline: true), person: library.person,
        songs: PreviewLibrary.playableSongs, playSong: { _ in }, importSongs: {},
        startSession: {}
    )
    .frame(width: width, height: 760)
    .environment(input)
    .environment(PreferencesModel.preview(library))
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

#Preview("After the sound devices changed, the narrowest window") {
    playPreview(width: 472, state: .stoppedByItself(.devicesChanged))
}

#Preview("A two-input interface, its input to choose") {
    playPreview(input: .aTwoInputInterface)
}

#Preview("A two-input interface, the narrowest window") {
    playPreview(width: 472, input: .aTwoInputInterface)
}

#Preview("A two-input interface, a wide window, its input beside the level") {
    playPreview(width: 1_280, input: .aTwoInputInterface)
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
    map.map(KeyTrigger(keyCode: 121), to: .clean)
    return PedalsSheet(model: PedalsModel.preview(map))
}
