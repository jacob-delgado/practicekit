import Library
import Practice
import SwiftUI

/// A guided session: the steps beside the main view, the current one open
/// with its coach, and the session's controls (docs/design.md, *Session*).
struct SessionView: View {
    @Bindable var model: SessionModel
    let song: Song?
    let close: () -> Void
    @Environment(TunerModel.self) private var tuner: TunerModel?

    var body: some View {
        HStack(spacing: 0) {
            if model.isFocused {
                StepList(model: model)
                    .frame(width: 200)
                Divider()
                VStack(spacing: 0) {
                    FocusedStep(model: model)
                    Divider()
                    main
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                StepsPanel(model: model)
                    .frame(width: 300)
                Divider()
                main
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Session")
        .toolbar { controls }
        .focusedSceneValue(\.session, model)
        .task {
            while !Task.isCancelled {
                model.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .sheet(isPresented: Binding(get: { model.isEnded }, set: { _ in })) {
            SessionSavedSheet(model: model, close: close)
        }
    }

    @ViewBuilder
    private var main: some View {
        if model.step.showsSong, let song, song.isPlayable {
            PlayerView(song: song, recordsPlaying: false).id(song.id)
        } else if model.step == .tune, let tuner {
            TunerView(model: tuner, ownTuner: model.next)
        } else if model.step == .chordChanges, let song, let chords = model.chords(for: song) {
            ChordChangesView(model: chords)
        } else if model.step == .scale, let scales = model.scales {
            ScaleView(model: scales)
        } else if model.step == .warmUp {
            WarmUpView(exercise: WarmUp.exercise(on: model.record.startedAt))
        } else {
            VStack(spacing: 12) {
                Text(model.step.title).font(.largeTitle.bold())
                Text(model.step.instructions)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            .padding()
            .accessibilityElement(children: .contain)
            .accessibilityLabel(model.step.title)
        }
    }

    @ToolbarContentBuilder
    private var controls: some ToolbarContent {
        ToolbarItemGroup {
            Button("Previous Step", systemImage: "backward.end") { model.previous() }
                .disabled(!model.canGoBack)
            Button(
                model.clock.isPaused ? "Resume" : "Pause",
                systemImage: model.clock.isPaused ? "play" : "pause"
            ) {
                model.togglePause()
            }
            Button("Next Step", systemImage: "forward.end") { model.next() }
                .disabled(!model.canGoForward)
            Button(model.isFocused ? "Leave Focus" : "Focus", systemImage: "scope") {
                model.isFocused.toggle()
            }
            Button("Finish", systemImage: "flag.checkered") { model.finish() }
        }
    }
}

/// The steps, with the session's time; the current step open with its coach.
private struct StepsPanel: View {
    let model: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Session").font(.headline)
                Spacer()
                Text(Self.clock(model.elapsed)).monospacedDigit()
                    .accessibilityLabel("Session time \(Self.spoken(model.elapsed))")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(model.kinds.enumerated()), id: \.offset) { index, kind in
                        if index == model.index {
                            CurrentStep(model: model)
                        } else {
                            Button {
                                model.go(to: index)
                            } label: {
                                HStack {
                                    Image(
                                        systemName: index < model.index
                                            ? "checkmark.circle" : "circle"
                                    )
                                    .accessibilityHidden(true)
                                    Text(kind.title)
                                    Spacer()
                                    Text("\(model.record.orderedSteps[index].plannedMinutes) min")
                                        .monospacedDigit()
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .padding(16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Steps")
    }

    static func clock(_ seconds: Double) -> String {
        let whole = Int(max(0, seconds.rounded()))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    static func spoken(_ seconds: Double) -> String {
        Duration.seconds(max(0, seconds.rounded())).formatted(
            .units(allowed: [.minutes, .seconds], width: .wide))
    }
}

/// The open step: its countdown, instructions and coach.
private struct CurrentStep: View {
    let model: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(model.step.title).font(.title3.bold())
                Spacer()
                let remaining = model.stepRemaining
                Text(
                    remaining >= 0
                        ? StepsPanel.clock(remaining) : "+" + StepsPanel.clock(-remaining)
                )
                .monospacedDigit()
                .accessibilityLabel(
                    remaining >= 0
                        ? "\(StepsPanel.spoken(remaining)) left"
                        : "\(StepsPanel.spoken(-remaining)) over")
            }
            if model.step.countsReps {
                CoachView(model: model)
            } else if model.step == .rest {
                Text("Off the guitar. Your flash cards are ready.")
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }
}

/// Cold run, then clean in a row; help when it is not going well.
private struct CoachView: View {
    let model: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.coach.awaitsColdRun {
                Text("Cold run first: play it once before warming up on it.")
                HStack {
                    Button("It was clean") { model.record(.clean) }
                    Button("It wasn't") { model.record(.miss) }
                }
            } else {
                Text(
                    model.coach.hasPassed
                        ? "Passed: \(model.coach.target) clean in a row." : "Clean in a row")
                HStack(spacing: 6) {
                    ForEach(0..<model.coach.target, id: \.self) { dot in
                        Image(systemName: dot < model.coach.streak ? "circle.fill" : "circle")
                            .foregroundStyle(dot < model.coach.streak ? .green : .secondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(model.coach.streak) of \(model.coach.target) clean in a row")
                .accessibilityAddTraits(.isStaticText)
                HStack {
                    Button("Clean") { model.record(.clean) }
                        .help("Clean (Return)")
                    Button("Miss") { model.record(.miss) }
                        .help("Miss (Delete)")
                }
            }
            if let help = model.help {
                HelpCard(
                    help: help, taken: model.taken, take: model.take, dismiss: model.dismissHelp)
            } else {
                HStack {
                    Button("I'm stuck") { model.askForHelp("stuck") }
                    Button("Feeling tense") { model.askForHelp("tense") }
                }
                // Borderless, not link: these are actions, and a link tells
                // VoiceOver it goes somewhere.
                .buttonStyle(.borderless)
            }
        }
    }
}

private struct HelpCard: View {
    let help: SessionModel.Help
    let taken: Set<String>
    let take: (String) -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(help.title).font(.headline)
            ForEach(help.suggestions, id: \.self) { suggestion in
                HStack(alignment: .firstTextBaseline) {
                    Text("• \(suggestion)")
                    Spacer()
                    if taken.contains(suggestion) {
                        Label("Trying It", systemImage: "checkmark").foregroundStyle(.green)
                    } else {
                        Button("I'll Try This") { take(suggestion) }
                            .accessibilityLabel("Try: \(suggestion)")
                    }
                }
            }
            Button("Got it", action: dismiss)
        }
        .padding(10)
        .background(.yellow.opacity(0.15), in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(help.title)
    }
}

/// Focus: the step names at the side, each a button to jump to it.
private struct StepList: View {
    let model: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(StepsPanel.clock(model.elapsed)).font(.title2.monospacedDigit())
                .accessibilityLabel("Session time \(StepsPanel.spoken(model.elapsed))")
            ForEach(Array(model.kinds.enumerated()), id: \.offset) { index, kind in
                Button {
                    model.go(to: index)
                } label: {
                    Label(
                        kind.title,
                        systemImage: index == model.index
                            ? "arrowtriangle.right.fill"
                            : index < model.index ? "checkmark.circle" : "circle"
                    )
                    .fontWeight(index == model.index ? .bold : .regular)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Steps")
    }
}

/// Focus: the current step large, its countdown readable from across the room.
private struct FocusedStep: View {
    let model: SessionModel

    var body: some View {
        VStack(spacing: 12) {
            Text(model.step.title).font(.largeTitle.bold())
            let remaining = model.stepRemaining
            Text(remaining >= 0 ? StepsPanel.clock(remaining) : "+" + StepsPanel.clock(-remaining))
                .font(.system(size: 64, weight: .light).monospacedDigit())
                .accessibilityLabel(
                    remaining >= 0
                        ? "\(StepsPanel.spoken(remaining)) left"
                        : "\(StepsPanel.spoken(-remaining)) over")
            if model.step.countsReps {
                CoachView(model: model)
                    .font(.title3)
                    .controlSize(.large)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}
