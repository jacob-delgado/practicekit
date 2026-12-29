import AudioEngine
import Journal
import Library
import SwiftUI

/// Play's looper: what it keeps time with, the loop's length, and Record,
/// Undo and Clear, under a disclosure at the page's end, closed until
/// asked for, as most of Play's visits are to play through the rig. Its
/// labels sit in a column of their own, as a Mac form's do.
struct LooperView: View {
    @Bindable var model: LooperModel
    /// Stops anything else playing along: one backing at a time.
    let starting: () -> Void
    /// Scrolls Play's page to show why Start Looper didn't start, under
    /// it: the reason comes in below a Start Looper at the window's foot,
    /// out of sight, where nothing a person saw happened.
    let revealWhyItCantStart: () -> Void
    /// The person practicing's preferences; a preview without them shows
    /// the defaults.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?
    /// Whether the looper is open, as the person practicing left it.
    private var isShown: Binding<Bool> {
        Binding(
            get: { preferences?.showsLooper ?? false },
            set: { preferences?.set(\.showsLooper, to: $0) })
    }
    @Environment(\.undoManager) private var undoManager
    /// Start Looper's keyboard focus, which it takes as Stop Looper or a
    /// stopped looper's Clear, pressed, goes with the row it sat in.
    @FocusState private var startFocused: Bool
    /// VoiceOver's focus on what Stop Looper kept, as Stop goes.
    @AccessibilityFocusState private var stoppedFocused: Bool
    /// How many times Start Looper was pressed and the looper didn't
    /// start, each one showing why.
    @State private var startsRefused = 0

    /// What ``revealWhyItCantStart`` scrolls to.
    static let whyItCantStartID = "Looper can't start"

    var body: some View {
        Disclosure(isExpanded: isShown) {
            VStack(alignment: .leading, spacing: 12) {
                // What a looper is for, which its controls don't say. Above
                // the form, not in its column: there its one line set the
                // column's width, wider than Play's page at the smallest
                // window.
                Text("Record a few bars of chords, then play over them as they loop.")
                    .fixedSize(horizontal: false, vertical: true)
                form
            }
            .padding(.top, 6)
        } label: {
            Text(title).fontWeight(.medium)
        }
        // After the press's update, once the reason is in the page.
        .task(id: startsRefused) { if startsRefused > 0 { revealWhyItCantStart() } }
        .onAppear { model.undoClear.open(on: undoManager) }
        .onChange(of: undoManager) { _, undoManager in model.undoClear.open(on: undoManager) }
        // Undo can't show what it put back once Play has gone, and the
        // looper stops as it goes.
        .onDisappear {
            model.undoClear.close()
            model.stop()
        }
    }

    /// The looper's settings and buttons, their labels in a column of
    /// their own, as a Mac form's are.
    private var form: some View {
        Form {
            settings
            // What the next layer records: the raw input, before the
            // gate, amp and cabinet, is a thin sound, not "dry" pedals.
            LabeledContent("New layers") {
                Picker("New layers", selection: $model.throughRig) {
                    Text("As You Hear It").tag(true)
                    Text("Guitar Only, No Amp").tag(false)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            LabeledContent {
                // As wide as the column leaves, so the sentences under the
                // buttons wrap there: at their own width, the form ran
                // them past the page's edge.
                VStack(alignment: .leading, spacing: 8) { buttons }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                // No label of its own: the buttons say what they do.
                EmptyView()
            }
        }
        .formStyle(.columns)
    }

    /// What it keeps time with, how fast, and how long a loop is: fixed
    /// once it has a layer.
    @ViewBuilder
    private var settings: some View {
        LabeledContent("Keep time with") {
            Picker("Keep time with", selection: $model.backing) {
                ForEach(DrumGroove.Style.allCases) {
                    Text($0.rawValue).tag(LooperModel.Backing.groove($0))
                }
                Text("Click").tag(LooperModel.Backing.click)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
        }
        .disabled(!model.isEmpty)
        LabeledContent("Tempo") {
            PlusMinus(
                names: .init(fewer: "Slower", more: "Faster"), value: $model.bpm,
                range: PlayAlongModel.bpmRange
            ) {
                TempoField(bpm: $model.bpm, range: PlayAlongModel.bpmRange)
            }
            .fixedSize()
        }
        .disabled(!model.isEmpty)
        LabeledContent("Length") {
            Picker("Length", selection: $model.bars) {
                ForEach([1, 2, 4], id: \.self) {
                    Text("\($0) bar\($0 == 1 ? "" : "s")").tag($0)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
        }
        .disabled(!model.isEmpty)
    }

    /// The disclosure's title: whether the looper is on, paused or
    /// stopped, so closing it can't hide a loop that plays, waits for the
    /// amp or keeps its layers.
    private var title: String {
        switch model.power {
        case .off: "Looper"
        case .on: "Looper: on"
        case .stopped: "Looper: stopped"
        case .paused: "Looper: paused"
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch model.power {
        case .off:
            startButton
            if let notice = model.notice {
                Text(notice.sentence)
                    .fixedSize(horizontal: false, vertical: true)
            }
            whyItCantStart
        case .stopped:
            // As a hardware looper's Stop: the loop is kept until Clear.
            HStack(spacing: 12) {
                startButton
                Button("Clear", systemImage: "trash") {
                    model.clear()
                    startFocused = true
                }
            }
            Text(Self.stopped(layers: model.layers))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($stoppedFocused)
            whyItCantStart
        case .on, .paused:
            inTheRig
        }
    }

    /// What keeps the rig from playing, under Start Looper, which turns
    /// it on: Play's note says it too, but at the page's top, out of sight
    /// from here, where pressing Start Looper did nothing a person saw.
    @ViewBuilder
    private var whyItCantStart: some View {
        if let problem = model.rigProblem {
            InputProblemView(problem: problem, turnOn: model.turnOn(by: "Start Looper"))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Looper can't start")
                .id(Self.whyItCantStartID)
        }
    }

    private var startButton: some View {
        Button("Start Looper", systemImage: "repeat") {
            starting()
            model.start()
            if !model.isOn { startsRefused += 1 }
        }
        .focused($startFocused)
    }

    /// Record, Undo, Clear and Stop Looper, and what it is doing.
    @ViewBuilder
    private var inTheRig: some View {
        // Paused, its clock stops with the amp: only Stop Looper acts.
        let isPaused = model.power != .on
        // Stop Looper on a line of its own where the four don't fit side
        // by side, as on Play's page at the smallest window, where they
        // were cut to "Over…" and "Stop L…".
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                layerButtons(isPaused: isPaused)
                stopButton
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) { layerButtons(isPaused: isPaused) }
                stopButton
            }
        }
        if case .paused(let reason, let droppedLayer) = model.power {
            LooperPauseNote(
                reason: reason, droppedLayer: droppedLayer, layers: model.layers,
                turnOn: model.rigTurnOn, turnRigOn: model.turnRigOn,
                startsRefused: model.rigStartsRefused)
        } else {
            Text(model.notice?.sentence ?? model.status)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Record or Overdub, Undo and Clear, which act on the layers.
    @ViewBuilder
    private func layerButtons(isPaused: Bool) -> some View {
        Button(model.layers == 0 ? "Record" : "Overdub", systemImage: "record.circle") {
            model.record()
        }
        .disabled(isPaused || model.phase == .armed || model.phase == .recording)
        Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }
            .disabled(isPaused || model.layers == 0)
        Button("Clear", systemImage: "trash") { model.clear() }
            .disabled(isPaused || model.layers == 0)
    }

    private var stopButton: some View {
        Button("Stop Looper", systemImage: "stop.fill") {
            model.stop()
            // Start Looper comes in Stop's place; what Stop kept is
            // said under it, and a first loop cut short is announced.
            startFocused = true
            stoppedFocused = model.power == .stopped
        }
    }

    /// What a stopped looper keeps, the way on, and why the tempo and
    /// length above are dimmed: "Stopped. Your 2 layers are kept: Start
    /// Looper plays them from the top. Clear them to change the tempo or
    /// length."
    static func stopped(layers: Int) -> String {
        layers == 1
            ? "Stopped. Your 1 layer is kept: Start Looper plays it from the top. Clear it to "
                + "change the tempo or length."
            : "Stopped. Your \(layers) layers are kept: Start Looper plays them from the top. "
                + "Clear them to change the tempo or length."
    }
}

#Preview("Looper off") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true)
    return LooperView(
        model: LooperModel(play: play, offline: true), starting: {}, revealWhyItCantStart: {}
    )
    .frame(width: 720, alignment: .leading)
    .padding()
}

#Preview("Looper on, ready to record") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true)
    let looper = LooperModel(play: play, offline: true)
    looper.start()
    return LooperView(model: looper, starting: {}, revealWhyItCantStart: {})
        .frame(width: 720, alignment: .leading)
        .padding()
        .environment(looperOpen())
}

#Preview("Looper paused with the amp off") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true)
    let looper = LooperModel(play: play, offline: true)
    looper.start()
    play.toggle()
    return LooperView(model: looper, starting: {}, revealWhyItCantStart: {})
        .frame(width: 720, alignment: .leading)
        .padding()
        .environment(looperOpen())
}

#Preview("Looper stopped, 2 layers kept") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true)
    return LooperView(
        model: LooperModel.stopped(in: play, layers: 2), starting: {}, revealWhyItCantStart: {}
    )
    .frame(width: 720, alignment: .leading)
    .padding()
    .environment(looperOpen())
}

#Preview("Looper that can't start, the microphone not allowed") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true,
        state: .unavailable(.microphoneNotAllowed))
    return LooperView(
        model: LooperModel(play: play, offline: true), starting: {}, revealWhyItCantStart: {}
    )
    .frame(width: 720, alignment: .leading)
    .padding()
    .environment(looperOpen())
}

#Preview("Looper that can't start, no sound input") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true,
        state: .unavailable(.noInput))
    return LooperView(
        model: LooperModel(play: play, offline: true), starting: {}, revealWhyItCantStart: {}
    )
    .frame(width: 720, alignment: .leading)
    .padding()
    .environment(looperOpen())
}

#Preview("Looper paused, the guitar's sound stopped") {
    // As the rig says it lost its input, which an offline rig never does.
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true,
        state: .stoppedByItself(.inputStopped)
    )
    let looper = LooperModel.inRig(of: play)
    return LooperView(model: looper, starting: {}, revealWhyItCantStart: {})
        .frame(width: 720, alignment: .leading)
        .padding()
        .environment(looperOpen())
}

/// Play's rig for a preview, in `state`.
@MainActor
private func previewRig(_ state: PlayModel.State = .stopped) -> PlayModel {
    PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true,
        state: state)
}

/// `looper`, open, on Play's page at the smallest window: 472 points,
/// inside the page's padding.
@MainActor
private func narrowest(_ looper: LooperModel) -> some View {
    LooperView(model: looper, starting: {}, revealWhyItCantStart: {})
        .padding(24)
        .frame(width: 472, alignment: .leading)
        .environment(looperOpen())
}

/// Preferences with the looper open, as the person practicing left it.
@MainActor
private func looperOpen() -> PreferencesModel {
    .preview(.empty()) { $0.showsLooper = true }
}

#Preview("Looper stopped, 1 layer kept, the narrowest page") {
    narrowest(LooperModel.stopped(in: previewRig(), layers: 1))
}

#Preview("Looper stopped, the most layers kept, the narrowest page") {
    narrowest(LooperModel.stopped(in: previewRig(), layers: LoopTrack.maximumLayers))
}

#Preview("Looper off, its first loop cut short, the narrowest page") {
    narrowest(LooperModel.firstLoopCut(in: previewRig()))
}

#Preview("Looper recording the first loop, the narrowest page") {
    narrowest(LooperModel.playing(in: previewRig(), layers: 0, at: .recording))
}

#Preview("Looper waiting for the top of the loop, the narrowest page") {
    narrowest(LooperModel.playing(in: previewRig(), layers: 2, at: .armed))
}

#Preview("Looper looping 3 layers, the narrowest page") {
    narrowest(LooperModel.playing(in: previewRig(), layers: 3, at: .looping))
}

#Preview("Looper paused, a layer left out, the narrowest page") {
    narrowest(LooperModel.inRig(of: previewRig(), layers: 2, leftOut: true))
}

#Preview("Looper paused, the sound devices changed, the narrowest page") {
    narrowest(LooperModel.inRig(of: previewRig(.stoppedByItself(.devicesChanged)), layers: 2))
}
