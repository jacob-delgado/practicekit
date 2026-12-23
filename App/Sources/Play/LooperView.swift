import AudioEngine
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
    @AppStorage(AppSettings.showsLooper, store: AppSettings.store) private var isShown = false
    @Environment(\.undoManager) private var undoManager
    /// Start Looper's keyboard focus, which it takes as Stop Looper or a
    /// stopped looper's Clear, pressed, goes with the row it sat in.
    @FocusState private var startFocused: Bool
    /// VoiceOver's focus on what Stop Looper kept, as Stop goes.
    @AccessibilityFocusState private var stoppedFocused: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isShown) {
            Form {
                // What a looper is for, which its controls don't say.
                LabeledContent {
                    Text("Record a few bars of chords, then play over them as they loop.")
                        .fixedSize(horizontal: false, vertical: true)
                } label: {
                    EmptyView()
                }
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
                    VStack(alignment: .leading, spacing: 8) { buttons }
                } label: {
                    // No label of its own: the buttons say what they do.
                    EmptyView()
                }
            }
            .formStyle(.columns)
            .padding(.top, 6)
        } label: {
            // The word opens it too, as a Mac disclosure's title does;
            // SwiftUI's opens only from its arrow.
            Text(title).fontWeight(.medium)
                .contentShape(.rect)
                .onTapGesture { isShown.toggle() }
        }
        .onAppear { model.undoClear.open(on: undoManager) }
        .onChange(of: undoManager) { _, undoManager in model.undoClear.open(on: undoManager) }
        // Undo can't show what it put back once Play has gone, and the
        // looper stops as it goes.
        .onDisappear {
            model.undoClear.close()
            model.stop()
        }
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
        }
    }

    private var startButton: some View {
        Button("Start Looper", systemImage: "repeat") {
            starting()
            model.start()
        }
        .focused($startFocused)
    }

    /// Record, Undo, Clear and Stop Looper, and what it is doing.
    @ViewBuilder
    private var inTheRig: some View {
        // Paused, its clock stops with the amp: only Stop Looper acts.
        let isPaused = model.power != .on
        HStack(spacing: 12) {
            Button(model.layers == 0 ? "Record" : "Overdub", systemImage: "record.circle") {
                model.record()
            }
            .disabled(isPaused || model.phase == .armed || model.phase == .recording)
            Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }
                .disabled(isPaused || model.layers == 0)
            Button("Clear", systemImage: "trash") { model.clear() }
                .disabled(isPaused || model.layers == 0)
            Button("Stop Looper", systemImage: "stop.fill") {
                model.stop()
                // Start Looper comes in Stop's place; what Stop kept is
                // said under it, and a first loop cut short is announced.
                startFocused = true
                stoppedFocused = model.power == .stopped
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
    UserDefaults.previews.set(false, forKey: AppSettings.showsLooper)
    return LooperView(model: LooperModel(play: play, offline: true), starting: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("Looper on, ready to record") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true)
    let looper = LooperModel(play: play, offline: true)
    looper.start()
    UserDefaults.previews.set(true, forKey: AppSettings.showsLooper)
    return LooperView(model: looper, starting: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("Looper paused with the amp off") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true)
    let looper = LooperModel(play: play, offline: true)
    looper.start()
    play.toggle()
    UserDefaults.previews.set(true, forKey: AppSettings.showsLooper)
    return LooperView(model: looper, starting: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("Looper stopped, 2 layers kept") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true)
    UserDefaults.previews.set(true, forKey: AppSettings.showsLooper)
    return LooperView(model: LooperModel.stopped(in: play, layers: 2), starting: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("Looper that can't start, the microphone not allowed") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true,
        state: .unavailable(.microphoneNotAllowed))
    UserDefaults.previews.set(true, forKey: AppSettings.showsLooper)
    return LooperView(model: LooperModel(play: play, offline: true), starting: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("Looper that can't start, no sound input") {
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true,
        state: .unavailable(.noInput))
    UserDefaults.previews.set(true, forKey: AppSettings.showsLooper)
    return LooperView(model: LooperModel(play: play, offline: true), starting: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("Looper paused, the guitar's sound stopped") {
    // As the rig says it lost its input, which an offline rig never does.
    let play = PlayModel(
        journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true,
        state: .stoppedByItself(.inputStopped)
    )
    let looper = LooperModel.inRig(of: play)
    UserDefaults.previews.set(true, forKey: AppSettings.showsLooper)
    return LooperView(model: looper, starting: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}
