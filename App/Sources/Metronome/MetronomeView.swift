import Metronome
import Practice
import SwiftUI

/// The metronome (docs/design.md, *Metronome*). Space starts and stops it.
struct MetronomeView: View {
    @Bindable var model: MetronomeModel

    var body: some View {
        Form {
            Section {
                tempo
                lights
                if let counting = Self.counting(model.settings.meter) {
                    Text(counting)
                }
            }
            Section("Rhythm") {
                Picker("Time signature", selection: meter) {
                    ForEach(Meter.offered, id: \.self) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                if !model.settings.meter.groupings.isEmpty {
                    Picker("Groups", selection: grouping) {
                        ForEach(model.settings.meter.groupings, id: \.self) { grouping in
                            Text(grouping.name).tag(Optional(grouping))
                        }
                    }
                    .pickerStyle(.segmented)
                }
                // Counted against the beat, whatever note gets it: in 6/8
                // "eighths" would be sixteenths, and 3 per beat clicks them.
                Picker("Clicks", selection: $model.settings.clicksPerBeat) {
                    ForEach(1...4, id: \.self) { Text("\($0) per beat").tag($0) }
                }
                .pickerStyle(.segmented)
                // Beats grouped, or set by hand by clicking the lights,
                // match no segment, so none shows chosen.
                Picker("Emphasis", selection: emphasis) {
                    ForEach(emphasisPresets, id: \.self) { preset in
                        Text(name(of: preset)).tag(Optional(preset))
                    }
                }
                .pickerStyle(.segmented)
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
                    LabeledContent("Play") {
                        PlusMinus(
                            "Bars played", value: $model.settings.gapBarsOn, in: 1...8,
                            names: .init(fewer: "Fewer Bars Played", more: "More Bars Played"),
                            text: Self.bars(model.settings.gapBarsOn), minWidth: Self.valueWidth)
                    }
                    LabeledContent("Then silent") {
                        PlusMinus(
                            "Bars silent", value: $model.settings.gapBarsOff, in: 1...8,
                            names: .init(fewer: "Fewer Bars Silent", more: "More Bars Silent"),
                            text: Self.bars(model.settings.gapBarsOff), minWidth: Self.valueWidth)
                    }
                }
                Toggle("Speed trainer: faster after clean runs", isOn: trainer)
                    // A grouped form draws the title apart from the switch;
                    // the switch carries it too, so it's found by name.
                    .accessibilityLabel("Speed trainer: faster after clean runs")
                if model.settings.trainerStepBPM > 0 {
                    LabeledContent("Each step adds") {
                        PlusMinus(
                            "Each step adds", value: $model.settings.trainerStepBPM, in: 1...20,
                            names: .init(fewer: "Smaller Step", more: "Bigger Step"),
                            text: "\(model.settings.trainerStepBPM) BPM", minWidth: Self.valueWidth)
                    }
                    LabeledContent("After clean runs in a row") {
                        PlusMinus(
                            "Clean runs in a row", value: $model.settings.trainerCleanRuns,
                            in: 1...10,
                            names: .init(fewer: "Fewer Clean Runs", more: "More Clean Runs"),
                            text: "\(model.settings.trainerCleanRuns)", minWidth: Self.valueWidth)
                    }
                    LabeledContent("Up to") {
                        PlusMinus(
                            "Top tempo", value: $model.settings.trainerCapBPM,
                            in: MetronomeSettings.tempoRange, step: 5,
                            names: .init(fewer: "Lower Top Tempo", more: "Raise Top Tempo"),
                            text: "\(Int(model.settings.trainerCapBPM)) BPM",
                            minWidth: Self.valueWidth)
                    }
                    trainerRuns
                }
            }
            if let problem = model.problem {
                TintedIconLabel.problem(problem)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 560)
        .focusedSceneValue(\.metronome, model)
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
                .labelStyle(.evenIcon)
            TempoField(
                bpm: $model.settings.tempoBPM, range: MetronomeSettings.tempoRange,
                font: .system(size: 32, weight: .semibold)
            )
            .frame(minWidth: 140)
            Button("Faster", systemImage: "plus") { model.nudge(1) }
                .labelStyle(.evenIcon)
            // Whole BPM without `step`: a step draws a tick mark for every
            // tempo, 211 of them, which run together into a bar.
            Slider(value: wholeTempo, in: MetronomeSettings.tempoRange) {
                Text("Tempo")
            }
            .labelsHidden()
            .accessibilityLabel("Tempo")
            // A step a press, as the − and + buttons: the slider has no
            // step of its own (see wholeTempo).
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.nudge(1)
                case .decrement: model.nudge(-1)
                @unknown default: break
                }
            }
            Button("Tap Tempo", action: model.tap)
            Button(model.isRunning ? "Stop" : "Start", action: model.toggle)
                .keyboardShortcut(.space, modifiers: [])
                .buttonStyle(.borderedProminent)
        }
    }

    private var wholeTempo: Binding<Double> {
        Binding(
            get: { model.settings.tempoBPM },
            set: { value in
                // Written only when the whole BPM changes: each write
                // reaches the audio engine.
                let whole = value.rounded()
                if whole != model.settings.tempoBPM { model.settings.tempoBPM = whole }
            })
    }

    /// Room for the widest stepped value, "240 BPM", so the rows' buttons
    /// line up.
    private static let valueWidth: CGFloat = 64

    /// "1 bar", "3 bars".
    private static func bars(_ count: Int) -> String { count == 1 ? "1 bar" : "\(count) bars" }

    /// What a beat is in a meter counted in eighths; nil in quarters.
    private static func counting(_ meter: Meter) -> String? {
        if meter.isCompound {
            return "In \(meter.name) a beat is a dotted quarter note, \(meter.countedBeats) to a "
                + "bar, each three eighths: the tempo counts dotted quarters."
        }
        return meter.noteValue == 8
            ? "In \(meter.name) each beat is an eighth note: the tempo counts eighths." : nil
    }

    /// The beat lights, saying under them that they can be clicked.
    private var lights: some View {
        VStack(alignment: .leading, spacing: 6) {
            lightRow
            Text("Click a light to change its beat: strong accent, accent, normal or silent.")
                .font(.callout)
        }
    }

    private var lightRow: some View {
        HStack(spacing: 10) {
            ForEach(0..<model.settings.beatsPerBar, id: \.self) { beat in
                let emphasis = model.settings.emphasis(ofBeat: beat)
                Button {
                    model.cycle(beat: beat)
                } label: {
                    BeatLight(emphasis: emphasis, isLit: model.beat == beat)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Beat \(beat + 1): \(Self.word(emphasis))")
            }
        }
        // As tall as a strong accent's light, so the form keeps still
        // whichever the bar has.
        .frame(minHeight: BeatLight.largest)
    }

    /// The presets but the groupings, which have a row of their own.
    private var emphasisPresets: [EmphasisPreset] {
        model.settings.presets.filter { $0.grouping == nil }
    }

    /// The preset the beats match, unless a grouping.
    private var emphasis: Binding<EmphasisPreset?> {
        Binding(
            get: { model.settings.preset.flatMap { $0.grouping == nil ? $0 : nil } },
            set: { preset in preset.map { model.settings.apply($0) } })
    }

    /// The grouping the beats match, if they match one.
    private var grouping: Binding<BeatGrouping?> {
        Binding(
            get: { model.settings.preset?.grouping },
            set: { grouping in grouping.map { model.settings.apply(.grouped($0)) } })
    }

    private func name(of preset: EmphasisPreset) -> String {
        switch preset {
        case .accentOnOne: "Accent on 1"
        case .allEven: "All Even"
        case .backbeat: model.settings.meter.beats == 2 ? "2 Only" : "2 and 4 Only"
        case .grouped(let grouping): grouping.name
        }
    }

    private var meter: Binding<Meter> {
        Binding(get: { model.settings.meter }, set: { model.settings.setMeter($0) })
    }

    private var gap: Binding<Bool> {
        Binding(
            get: { model.settings.gapBarsOn > 0 },
            set: { on in
                model.settings.gapBarsOn = on ? 2 : 0
                model.settings.gapBarsOff = on ? 1 : 0
            })
    }

    /// Clean and Miss for each run, and the count toward the next step.
    private var trainerRuns: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button("Clean") { model.clean() }
                Button("Miss") { model.miss() }
                Text(
                    "\(model.trainer.cleanInARow) of \(model.settings.trainerCleanRuns) clean in a row"
                )
                .monospacedDigit()
            }
            .disabled(!model.canRecordRun)
            Text(
                "After each run, press Clean (Return) or Miss (Delete). \(Rep.cleanMeans) A miss holds the tempo."
            )
            .fixedSize(horizontal: false, vertical: true)
        }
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

    private static func word(_ emphasis: BeatEmphasis) -> String {
        switch emphasis {
        case .strongAccent: "strong accent"
        case .accent: "accent"
        case .normal: "normal"
        case .silent: "silent"
        }
    }
}

/// A beat's light, told apart by shape as well as color: an accent is a
/// larger amber light, a strong accent the same ringed, a normal beat a
/// blue one, and a silent beat an empty dashed ring. Each is outlined, so
/// it stands out from the card at 3:1 whatever its color. Lit, it is
/// brighter and ringed.
private struct BeatLight: View {
    let emphasis: BeatEmphasis
    let isLit: Bool

    /// The widest light, a strong accent's with its ring.
    static let largest: CGFloat = 48

    var body: some View {
        ZStack {
            if emphasis == .strongAccent {
                Circle().strokeBorder(isLit ? .primary : .secondary, lineWidth: 2)
            }
            light
                .overlay(Circle().stroke(.primary.opacity(isLit ? 0.8 : 0), lineWidth: 2))
                .frame(width: lightSize, height: lightSize)
        }
        .frame(width: size, height: size)
        .contentShape(.circle)
    }

    @ViewBuilder private var light: some View {
        switch emphasis {
        case .strongAccent, .accent: disc(.orange)
        case .normal: disc(.blue)
        case .silent:
            Circle().strokeBorder(.secondary, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
        }
    }

    /// A filled light: unlit, dimmer but still its color.
    private func disc(_ color: Color) -> some View {
        Circle()
            .fill(color.opacity(isLit ? 1 : 0.6))
            .overlay(Circle().strokeBorder(.secondary, lineWidth: 1.5))
    }

    /// The light itself, inside a strong accent's ring.
    private var lightSize: CGFloat {
        switch emphasis {
        case .strongAccent, .accent: 38
        case .normal, .silent: 28
        }
    }

    private var size: CGFloat { emphasis == .strongAccent ? Self.largest : lightSize }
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

#Preview("Beats set by hand: 1 accented, 3 silent") {
    let model = MetronomeModel(offline: true)
    model.settings.setEmphasis(.silent, ofBeat: 2)
    return MetronomeView(model: model)
        .frame(width: 560, height: 780)
}

/// A metronome in `meter`, grouped as the first of its groupings.
@MainActor
private func grouped(_ meter: Meter) -> MetronomeModel {
    let model = MetronomeModel(offline: true)
    model.settings.setMeter(meter)
    if let grouping = meter.groupings.first { model.settings.apply(.grouped(grouping)) }
    return model
}

#Preview("7/8 grouped 2+2+3, clicking") {
    let model = grouped(Meter(beats: 7, noteValue: 8))
    model.toggle()
    return MetronomeView(model: model)
        .frame(width: 560, height: 780)
}

#Preview("5/4 grouped 3+2") {
    MetronomeView(model: grouped(Meter(beats: 5, noteValue: 4)))
        .frame(width: 560, height: 780)
}

#Preview("Gap click and speed trainer on, 6/8") {
    let model = MetronomeModel(offline: true)
    model.settings.setMeter(Meter(beats: 6, noteValue: 8))
    model.settings.gapBarsOn = 2
    model.settings.gapBarsOff = 1
    model.settings.trainerStepBPM = 5
    model.settings.trainerCapBPM = model.settings.tempoBPM + 20
    return MetronomeView(model: model)
        .frame(width: 560, height: 780)
}

#Preview("Speed trainer counting clean runs") {
    let model = MetronomeModel(offline: true)
    model.settings.trainerStepBPM = 5
    model.settings.trainerCleanRuns = 3
    model.settings.trainerCapBPM = model.settings.tempoBPM + 20
    model.toggle()
    model.clean()
    // Tall enough to show the Practice section below the fold.
    return MetronomeView(model: model)
        .frame(width: 560, height: 1_100)
}

#Preview("Stopped, dark") {
    MetronomeView(model: MetronomeModel(offline: true))
        .frame(width: 560, height: 780)
        .preferredColorScheme(.dark)
}
