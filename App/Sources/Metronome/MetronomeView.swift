import AudioEngine
import Metronome
import Practice
import SwiftUI

/// The metronome (docs/design.md, *Metronome*). Space starts and stops it;
/// while it can't reach the speakers, its top says why in Start's place,
/// with Try Again (``MetronomeProblem``).
struct MetronomeView: View {
    @Bindable var model: MetronomeModel
    /// The beat of the bar the song's own click last played, which only
    /// its lights read (``SongBeatLights``).
    @State private var songBeat = ShownBeat()
    @AccessibilityFocusState private var focus: MetronomeFocus?

    /// The metronome, or the song's own click beside it while it has found
    /// beats: the bar's and ⌘K's click, pressed alike.
    private var click: Click { Click(metronome: model) }

    var body: some View {
        Form {
            Section {
                if let reason = click.whyUnheard {
                    MetronomeProblem(click: click, reason: reason, focus: $focus)
                }
                tempo
                if let song = songWhoseClickShows {
                    SongBeatLights(beats: song.bar.beats, shown: songBeat)
                    Text(
                        "The song's click is set in the player, in its Click row: the settings "
                            + "below are the metronome's.")
                } else {
                    BeatLightRow(model: model)
                }
                if let counting = Self.counting(model.settings.meter) {
                    Text(counting)
                }
                if let spacing = Self.spacing(of: model.settings) {
                    Text(spacing)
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
                if model.settings.preset == .backbeat {
                    Text(backbeat).fixedSize(horizontal: false, vertical: true)
                }
            }
            // The song's click plays none of these.
            .disabled(songWhoseClickShows != nil)
            Section("Sound") {
                Picker("Click sound", selection: $model.settings.sound) {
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
                // Speakers beside the slider, not its value labels: a Mac
                // slider makes those buttons, nameless with the symbol
                // hidden.
                LabeledContent("Volume") {
                    HStack {
                        Image(systemName: "speaker.fill").accessibilityHidden(true)
                        Slider(value: $model.settings.volume, in: 0...1) { Text("Volume") }
                            .labelsHidden()
                        Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
                    }
                }
                if let latency = model.latency {
                    Text(
                        "Each click is heard about \(latency.formatted(.units(allowed: [.milliseconds]))) after its beat."
                    )
                }
            }
            .disabled(songWhoseClickShows != nil)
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
            .disabled(songWhoseClickShows != nil)
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 560)
        .focusedSceneValue(\.metronome, model)
        .task {
            while !Task.isCancelled {
                model.pollBeat()
                songBeat.beat = songWhoseClickShows?.clickBeatHeard
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    /// The song whose own click the window shows, in place of the
    /// metronome's; nil while it shows the metronome.
    private var songWhoseClickShows: PlayerModel? {
        click.handOff.showsTheSongsClick ? click.player : nil
    }

    @ViewBuilder
    private var tempo: some View {
        if let song = songWhoseClickShows {
            SongClickRow(
                song: song, title: click.songsClickTitle(song), note: click.songsClickNote(song),
                isClicking: click.isRunning, toggle: click.toggle)
        } else {
            metronomeTempo
        }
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

    /// What clicking only the backbeat is for, which its name doesn't say,
    /// and what to do: in 2/4, 2 alone. The count-in clicks every beat, so
    /// 1 is heard before it goes quiet.
    private var backbeat: String {
        let isTwo = model.settings.meter.beats == 2
        let feel =
            isTwo
            ? "tap your foot on 1, and the click answers on 2."
            : "tap your foot on 1 and 3, and the click answers on 2 and 4."
        let countIn =
            model.settings.countInBars > 0
            ? "The count-in clicks every beat first, so you hear where 1 is."
            : "Set a count-in to hear every beat first."
        return "The backbeat, where a drummer's snare usually hits: \(feel) \(countIn)"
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
                "After each run, press Clean (Return) or Miss (Delete). \(PracticeStep.cleanMeansOfAnyRun) A miss holds the tempo."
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
}

/// The metronome's own tempo row.
extension MetronomeView {
    /// The tempo and the buttons that start and set it, with the slider
    /// on a row of its own: beside them, it took the width the buttons'
    /// words needed, and "Start the Click", Space's, was cut.
    private var metronomeTempo: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                PlusMinus(
                    names: .init(
                        fewer: "Click Slower", more: "Click Faster",
                        fewerHelp: model.settings.nudgeHelp(by: -1),
                        moreHelp: model.settings.nudgeHelp(by: 1)),
                    value: $model.steppedTempo, range: MetronomeSettings.tempoRange
                ) {
                    TempoField(
                        bpm: $model.settings.tempoBPM, range: MetronomeSettings.tempoRange,
                        font: .system(size: 32, weight: .semibold)
                    )
                    .frame(minWidth: 140)
                }
                Spacer()
                Button("Tap Tempo", action: model.tap)
                    .fixedSize()
                // Hidden while the click can't play: Try Again, above,
                // takes its place.
                if click.whyUnheard == nil {
                    Button(
                        click.isRunning ? "Stop the Click" : "Start the Click",
                        action: click.toggle
                    )
                    .keyboardShortcut(.space, modifiers: [])
                    .buttonStyle(.borderedProminent)
                    .fixedSize()
                    .accessibilityFocused($focus, equals: .startOrStop)
                }
            }
            // A Try Again that worked took the reason and itself away, and
            // started the click: VoiceOver's focus on either goes to Stop,
            // in their place, rather than wherever it would fall.
            .onChange(of: click.whyUnheard == nil) { _, heard in
                if heard, focus == .reason || focus == .tryAgain { focus = .startOrStop }
            }
            // Whole BPM without `step`: a step draws a tick mark for every
            // tempo, 211 of them, which run together into a bar.
            Slider(value: wholeTempo, in: MetronomeSettings.tempoRange) {
                Text("Tempo")
            }
            .labelsHidden()
            // A step a press, as the − and + buttons: the slider has no
            // step of its own (see wholeTempo).
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.nudge(1)
                case .decrement: model.nudge(-1)
                @unknown default: break
                }
            }
        }
    }
}

/// The tempo slider's whole BPM, and the words the rows share.
extension MetronomeView {
    private var wholeTempo: Binding<Double> {
        Binding(
            get: { model.settings.tempoBPM },
            set: { value in
                // Written only when the whole BPM changes: each write
                // reaches the audio engine.
                let whole = value.rounded()
                if whole != model.settings.tempoBPM { model.settings.chooseTempo(whole) }
            })
    }

    /// Room for the widest stepped value, "240 BPM", so the rows' buttons
    /// line up.
    private static let valueWidth: CGFloat = 64

    /// "1 bar", "3 bars".
    private static func bars(_ count: Int) -> String { count == 1 ? "1 bar" : "\(count) bars" }

    /// How the click plays a tempo too slow or too fast for a click a
    /// beat; nil for one it clicks as set.
    private static func spacing(of settings: MetronomeSettings) -> String? {
        switch settings.spacing {
        case .asSet: nil
        case .twiceABeat:
            "Below \(Int(MetronomeSettings.tempoRange.lowerBound)) BPM the click plays twice a "
                + "beat, to keep time by."
        case .threeTimesABeat:
            "Below \(Int(MetronomeSettings.tempoRange.lowerBound)) BPM the click plays each "
                + "beat's three eighths, to keep time by."
        case .everyOtherBeat:
            "Above \(Int(MetronomeSettings.tempoRange.upperBound)) BPM the click plays every "
                + "other beat, so each can be heard."
        }
    }

    /// What a beat is in a meter counted in eighths; nil in quarters.
    private static func counting(_ meter: Meter) -> String? {
        if meter.isCompound {
            return "In \(meter.name) a beat is a dotted quarter note, \(meter.countedBeats) to a "
                + "bar, each three eighths: the tempo counts dotted quarters."
        }
        return meter.noteValue == 8
            ? "In \(meter.name) each beat is an eighth note: the tempo counts eighths." : nil
    }
}

/// The tempo row beside a song with found beats: its own click is the
/// click there is, following the band, so Start and Stop do what the
/// bar's button does, and the metronome's tempo, which nothing plays then,
/// gives way to the song's, which its speed sets: − and + step the song's
/// speed, as the bar's do.
private struct SongClickRow: View {
    let song: PlayerModel
    /// "Click: about 92 BPM", as the bar says it.
    let title: String
    /// "Following the band; tempo estimated", as the bar says it.
    let note: String
    let isClicking: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // − and + either side of the tempo, as in the bar.
            HStack(spacing: 12) {
                // No key: the Playback menu's Slower and Faster act on the
                // window in front, which this one isn't a song's.
                Button("Song Slower", systemImage: "minus") { song.nudgeSpeed(.slower) }
                    .labelStyle(.evenIcon)
                    .help("Play the song slower, and its click with it")
                    .disabled(!canNudgeSpeed(.slower))
                Text(title)
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                Button("Song Faster", systemImage: "plus") { song.nudgeSpeed(.faster) }
                    .labelStyle(.evenIcon)
                    .help("Play the song faster, and its click with it")
                    .disabled(!canNudgeSpeed(.faster))
                Spacer()
                Button(isClicking ? "Stop the Click" : "Start the Click", action: toggle)
                    .keyboardShortcut(.space, modifiers: [])
                    .buttonStyle(.borderedProminent)
            }
            Text(note)
            Text("− and + change the song's speed.")
        }
    }

    /// Whether − or + can move the song's speed: never while Song Tempo
    /// is open over it, which reads the song at the speed it opened at.
    private func canNudgeSpeed(_ nudge: SpeedNudge) -> Bool {
        !song.isShowingTempo && song.canNudgeSpeed(nudge)
    }
}

/// The lights for a song's own click: a light a click of its bar, the
/// first accented, lit as each plays. Its bar is set in the player. Only
/// these read the beat `shown`, so the form around them isn't drawn
/// again at each beat.
private struct SongBeatLights: View {
    let beats: Int
    let shown: ShownBeat

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<beats, id: \.self) { index in
                BeatLight(emphasis: index == 0 ? .accent : .normal, isLit: shown.beat == index)
            }
        }
        .frame(minHeight: BeatLight.largest)
        .accessibilityHidden(true)
    }
}

/// The window beside the sample song with its beats found, its own
/// click `on` or off; its click's level saves into a folder of its own,
/// `preview`'s, as a folder shared with a preview rendered alongside is
/// emptied under it.
@MainActor
private func besideASong(clicking on: Bool, for preview: String) -> MetronomeModel {
    let model = MetronomeModel(offline: true)
    let song = PlayerModel.preview(withFilesIn: "Metronome Window, \(preview)")
    song.beatSearch = .found
    song.foundBeatsBPM = song.song.tempo.bpm
    if on { Click.setSongsClick(on: true, of: song, beside: model) }
    model.open(song)
    return model
}

#Preview("Beside a paused song, its click on for when it plays") {
    MetronomeView(model: besideASong(clicking: true, for: "on for when it plays"))
        .frame(width: 560, height: 780)
}

#Preview("Beside a paused song, its click off") {
    MetronomeView(model: besideASong(clicking: false, for: "off"))
        .frame(width: 560, height: 780)
}

#Preview("Beside a paused song, its click played on") {
    let model = besideASong(clicking: false, for: "played on")
    Click(metronome: model).toggle()
    return MetronomeView(model: model)
        .frame(width: 560, height: 780)
}

#Preview("Couldn't reach the speakers") {
    MetronomeView(model: MetronomeModel(makePlayer: { throw MetronomePlayer.Failure.noOutput }))
        .frame(width: 560, height: 780)
}

#Preview("Couldn't reach the speakers, speed trainer on") {
    let model = MetronomeModel(makePlayer: { throw MetronomePlayer.Failure.noOutput })
    model.settings.trainerStepBPM = 5
    model.settings.trainerCleanRuns = 3
    model.settings.trainerCapBPM = model.settings.tempoBPM + 20
    // Tall enough to show the Practice section, Clean and Miss dimmed.
    return MetronomeView(model: model)
        .frame(width: 560, height: 1_100)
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

#Preview("A song's tempo at a quarter speed, twice a beat") {
    let model = MetronomeModel(offline: true)
    model.settings.tempoBPM = 23
    return MetronomeView(model: model)
        .frame(width: 560, height: 780)
}

#Preview("At the slowest tempo a person sets, 30 BPM: − dimmed") {
    let model = MetronomeModel(offline: true)
    model.settings.tempoBPM = 30
    return MetronomeView(model: model)
        .frame(width: 560, height: 780)
}

#Preview("At the fastest tempo a person sets, 240 BPM: + dimmed") {
    let model = MetronomeModel(offline: true)
    model.settings.tempoBPM = 240
    return MetronomeView(model: model)
        .frame(width: 560, height: 780)
}

#Preview("Stopped, dark") {
    MetronomeView(model: MetronomeModel(offline: true))
        .frame(width: 560, height: 780)
        .preferredColorScheme(.dark)
}
