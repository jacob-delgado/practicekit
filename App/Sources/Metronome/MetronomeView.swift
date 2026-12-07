import Metronome
import SwiftUI

/// The metronome (docs/design.md, *Metronome*). Space starts and stops it.
struct MetronomeView: View {
    @Bindable var model: MetronomeModel

    var body: some View {
        Form {
            Section {
                tempo
                lights
            }
            Section("Rhythm") {
                Picker("Time signature", selection: meter) {
                    ForEach(Self.meterNames.indices, id: \.self) { index in
                        Text(Self.meterNames[index]).tag(index)
                    }
                }
                .pickerStyle(.segmented)
                Picker("Clicks per beat", selection: $model.settings.clicksPerBeat) {
                    Text("Quarters").tag(1)
                    Text("Eighths").tag(2)
                    Text("Triplets").tag(3)
                    Text("Sixteenths").tag(4)
                }
                .pickerStyle(.segmented)
                HStack {
                    Text("Emphasis")
                    Spacer()
                    Button("Accent on 1") { model.settings.accentOnOne() }
                    Button("All even") { model.settings.allEven() }
                    Button("2 and 4 only") { model.settings.twoAndFourOnly() }
                }
            }
            Section("Sound") {
                Picker("Sound", selection: $model.settings.sound) {
                    Text("Click").tag(ClickSound.click)
                    Text("Woodblock").tag(ClickSound.woodblock)
                    Text("Hi-hat").tag(ClickSound.hiHat)
                    Text("Spoken").tag(ClickSound.spoken)
                }
                .pickerStyle(.segmented)
                Picker("Count-in", selection: $model.settings.countInBars) {
                    Text("None").tag(0)
                    Text("1 bar").tag(1)
                    Text("2 bars").tag(2)
                }
                .pickerStyle(.segmented)
                Slider(value: $model.settings.volume, in: 0...1) { Text("Volume") }
                if let latency = model.latency {
                    Text(
                        "Each click is heard about \(latency.formatted(.units(allowed: [.milliseconds]))) after its beat."
                    )
                }
            }
            Section("Practice") {
                Toggle("Gap click: play some bars, then leave some silent", isOn: gap)
                if model.settings.gapBarsOn > 0 {
                    Stepper(
                        "Play ^[\(model.settings.gapBarsOn) bar](inflect: true)",
                        value: $model.settings.gapBarsOn,
                        in: 1...8)
                    Stepper(
                        "Then \(model.settings.gapBarsOff) silent",
                        value: $model.settings.gapBarsOff, in: 1...8)
                }
                Toggle("Speed trainer: get faster as you go", isOn: trainer)
                if model.settings.trainerStepBPM > 0 {
                    Stepper(
                        "Add \(model.settings.trainerStepBPM) BPM",
                        value: $model.settings.trainerStepBPM, in: 1...20)
                    Stepper(
                        "Every ^[\(model.settings.trainerEveryBars) bar](inflect: true)",
                        value: $model.settings.trainerEveryBars,
                        in: 1...16)
                    Stepper(
                        "Up to \(Int(model.settings.trainerCapBPM)) BPM",
                        value: $model.settings.trainerCapBPM,
                        in: MetronomeSettings.tempoRange, step: 5)
                }
            }
            if let problem = model.problem {
                Text(problem)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 560)
        .task {
            while !Task.isCancelled {
                model.pollBeat()
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    private var tempo: some View {
        HStack(spacing: 12) {
            Button("Slower", systemImage: "minus") { model.nudge(-1) }
                .labelStyle(.iconOnly)
            TempoField(
                bpm: $model.settings.tempoBPM, range: MetronomeSettings.tempoRange,
                font: .system(size: 32, weight: .semibold)
            )
            .frame(minWidth: 140)
            Button("Faster", systemImage: "plus") { model.nudge(1) }
                .labelStyle(.iconOnly)
            Slider(value: $model.settings.tempoBPM, in: MetronomeSettings.tempoRange, step: 1) {
                Text("Tempo")
            }
            .labelsHidden()
            .accessibilityLabel("Tempo")
            Button("Tap Tempo", action: model.tap)
            Button(model.isRunning ? "Stop" : "Start", action: model.toggle)
                .keyboardShortcut(.space, modifiers: [])
                .buttonStyle(.borderedProminent)
        }
    }

    private var lights: some View {
        HStack(spacing: 10) {
            ForEach(0..<model.settings.beatsPerBar, id: \.self) { beat in
                let emphasis = model.settings.emphasis(ofBeat: beat)
                Button {
                    model.cycle(beat: beat)
                } label: {
                    Circle()
                        .fill(Self.color(emphasis).opacity(model.beat == beat ? 1 : 0.35))
                        .overlay(
                            Circle().stroke(
                                .primary.opacity(model.beat == beat ? 0.8 : 0), lineWidth: 2)
                        )
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Beat \(beat + 1): \(Self.word(emphasis))")
                .help("Click to change: accent, normal or silent")
            }
        }
    }

    private var meter: Binding<Int> {
        Binding(
            get: {
                MetronomeSettings.meters.firstIndex {
                    $0.0 == model.settings.beatsPerBar && $0.1 == model.settings.noteValue
                } ?? 2
            },
            set: { index in
                let meter = MetronomeSettings.meters[index]
                model.settings.setMeter(beats: meter.0, noteValue: meter.1)
            })
    }

    private var gap: Binding<Bool> {
        Binding(
            get: { model.settings.gapBarsOn > 0 },
            set: { on in
                model.settings.gapBarsOn = on ? 2 : 0
                model.settings.gapBarsOff = on ? 1 : 0
            })
    }

    private var trainer: Binding<Bool> {
        Binding(
            get: { model.settings.trainerStepBPM > 0 },
            set: { on in
                model.settings.trainerStepBPM = on ? 5 : 0
                model.settings.trainerCapBPM = max(
                    model.settings.trainerCapBPM, model.settings.tempoBPM + 20)
            })
    }

    private static let meterNames = MetronomeSettings.meters.map { "\($0.0)/\($0.1)" }

    private static func color(_ emphasis: BeatEmphasis) -> Color {
        switch emphasis {
        case .accent: .orange
        case .normal: .blue
        case .silent: .gray
        }
    }

    private static func word(_ emphasis: BeatEmphasis) -> String {
        switch emphasis {
        case .accent: "accent"
        case .normal: "normal"
        case .silent: "silent"
        }
    }
}

#Preview("Stopped, 4/4") {
    MetronomeView(model: MetronomeModel(offline: true))
        .frame(width: 560, height: 780)
}

#Preview("Clicking") {
    let model = MetronomeModel(offline: true)
    model.toggle()
    return MetronomeView(model: model)
        .frame(width: 560, height: 780)
}

#Preview("Gap click and speed trainer on, 6/8") {
    let model = MetronomeModel(offline: true)
    model.settings.setMeter(beats: 6, noteValue: 8)
    model.settings.gapBarsOn = 2
    model.settings.gapBarsOff = 1
    model.settings.trainerStepBPM = 5
    model.settings.trainerCapBPM = model.settings.tempoBPM + 20
    return MetronomeView(model: model)
        .frame(width: 560, height: 780)
}

#Preview("Stopped, dark") {
    MetronomeView(model: MetronomeModel(offline: true))
        .frame(width: 560, height: 780)
        .preferredColorScheme(.dark)
}
