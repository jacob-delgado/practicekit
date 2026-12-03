import Journal
import Library
import SwiftUI

/// The player for one song: its waveform, speed and key, with transport in
/// the toolbar and the mixer in the Inspector.
struct PlayerView: View {
    @State private var model: PlayerModel
    @State private var showsMixer = false
    @State private var renaming: SongSection?

    @Environment(SongStatusModel.self) private var songStatus: SongStatusModel?
    @State private var time: SongTime?
    private let recordsPlaying: Bool
    private let practice: (() -> Void)?

    /// The player for `song`. Outside a session, playing it is recorded as
    /// just playing and `practice` (when given) plans a session with it; in
    /// a session it is practice, recorded by the session.
    init(
        song: Song, recordsPlaying: Bool = true, guitarOff: Bool = false,
        practice: (() -> Void)? = nil
    ) {
        _model = State(initialValue: PlayerModel(song: song))
        self.recordsPlaying = recordsPlaying
        self.guitarOff = guitarOff
        self.practice = practice
    }

    /// Opened from Play to play along: the guitar part off once it loads.
    private let guitarOff: Bool

    var body: some View {
        content
            // No minimum size of its own: what fits inside (the status
            // control's variants, wrapping text) must never change the size
            // the split view gives the player, or the two resize each other
            // until AppKit stops the app (seen on CI's 1024-point screen).
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .navigationTitle(model.song.name)
            .navigationSubtitle(subtitle)
            .toolbar { toolbar }
            .inspector(isPresented: $showsMixer) {
                MixerInspector(model: model)
                    .inspectorColumnWidth(min: 260, ideal: 300)
            }
            .focusedSceneValue(\.player, model)
            .onChange(of: model.phase == .ready) { _, ready in
                if ready, guitarOff { model.playWithGuitarOff() }
            }
            .sheet(item: $renaming) { section in
                SectionNameSheet(title: "Rename Section", initial: section.name) {
                    model.rename(section, to: $0)
                }
            }
            .sheet(isPresented: $model.isNamingLoop) {
                SectionNameSheet(title: "Save Loop as Section", initial: "") {
                    model.saveLoop(as: $0)
                }
            }
            .task {
                if recordsPlaying {
                    model.onPlayed = { [song = model.song, songStatus] start, seconds in
                        songStatus?.recordPlay(of: song, from: start, seconds: seconds)
                    }
                }
                await model.load()
            }
            .task(id: model.isPlaying) { time = songStatus?.time(on: model.song) }
            .onDisappear {
                model.reportPlaying()
                model.saveNow()
            }
            .task(id: model.isPlaying) { await followPlayback() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView("Loading stems…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            EmptyStateView(
                title: "Can’t Play This Song", symbol: "exclamationmark.triangle", message: message)
        case .ready:
            ready
        }
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                CoverArtView(url: model.song.coverArt, fallbackSymbol: "music.note", size: 56)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.song.name).font(.system(.title, design: .serif, weight: .bold))
                    if let songStatus {
                        StatusControl(model: songStatus, song: model.song)
                    }
                    Label(recording.text, systemImage: recording.symbol)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    if let time {
                        Text(Self.describe(time))
                            .font(.callout)
                            .lineLimit(2)
                    }
                    if let key = model.keyGuess {
                        Label(PlayerModel.describe(key), systemImage: "music.quarternote.3")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .help(
                                "A guess from the song's sound: it can be wrong, most often naming the key a fifth away."
                            )
                    }
                }
            }
            if !model.sections.all.isEmpty {
                SectionStrip(model: model, renaming: $renaming)
            }
            WaveformView(
                peaks: model.peaks, durationSeconds: model.durationSeconds,
                positionSeconds: model.positionSeconds, loop: model.loop,
                seek: { model.seek(toSeconds: $0) }, setLoop: { model.setLoop($0) })
            HStack {
                Text(WaveformView.clock(model.positionSeconds))
                Spacer()
                if model.loop != nil {
                    Text("Pass \(model.loopPass)").monospacedDigit()
                    Picker("Stop after", selection: $model.stopAfterPasses) {
                        Text("Never").tag(Int?.none)
                        ForEach([3, 5, 10], id: \.self) { Text("\($0) passes").tag(Int?.some($0)) }
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    Button("Clear Loop") { model.setLoop(nil) }
                }
                Spacer()
                Text(WaveformView.clock(model.durationSeconds))
            }
            .monospacedDigit()
            controls
            if model.guitarIsOff {
                HStack {
                    Label("The guitar part is off: play it yourself.", systemImage: "guitars")
                    Button("Bring the Guitar Back") { model.bringGuitarBack() }
                }
            }
            TakesList(model: model)
        }
        .padding(24)
    }

    private var controls: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
            GridRow {
                Text("Speed").fontWeight(.medium)
                Slider(value: $model.speed, in: 0.5...1.25, step: 0.05)
                    .accessibilityLabel("Speed")
                    .accessibilityValue("\(Int((model.speed * 100).rounded())) percent")
                Text("\(Int((model.speed * 100).rounded()))%").monospacedDigit()
            }
            GridRow {
                Text("Key").fontWeight(.medium)
                // Two labeled buttons rather than a Stepper: plainer for a beginner,
                // and the Stepper's gray arrows fail the contrast audit.
                HStack(spacing: 8) {
                    Button("Lower Key", systemImage: "minus") {
                        model.keyShift = max(model.keyShift - 1, -12)
                    }
                    .labelStyle(.iconOnly)
                    .disabled(model.keyShift == -12)
                    Text(model.keyShift == 0 ? "Original" : String(format: "%+d", model.keyShift))
                        .monospacedDigit()
                        .frame(minWidth: 64)
                        .accessibilityLabel("Key")
                        .accessibilityValue(Self.spokenKey(model.keyShift))
                    Button("Raise Key", systemImage: "plus") {
                        model.keyShift = min(model.keyShift + 1, 12)
                    }
                    .labelStyle(.iconOnly)
                    .disabled(model.keyShift == 12)
                }
            }
            GridRow {
                Text("Record").fontWeight(.medium)
                Button(
                    model.isRecording ? "Stop Recording" : "Record",
                    systemImage: model.isRecording ? "stop.circle.fill" : "record.circle"
                ) {
                    model.toggleRecording()
                }
                .tint(.red)
                .help("Record yourself playing along (R)")
            }
            if model.hasBeats {
                GridRow {
                    Text("Click").fontWeight(.medium)
                    Toggle("Click on the song's beats", isOn: $model.clickIsOn)
                        .help(
                            "A click that follows the band, even where it speeds up or slows down")
                }
            }
            if !model.sections.all.isEmpty {
                GridRow {
                    Text("Rig changes").fontWeight(.medium)
                    Picker("Rig changes", selection: $model.rigSwitching) {
                        Text("By Section").tag(SongSections.RigSwitching.bySection)
                        Text("With My Pedal").tag(SongSections.RigSwitching.withPedal)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help("Give a section a rig from its menu above the waveform")
                }
            }
        }
    }

    /// What playing records now (docs/design.md, *Songs*: a banner says
    /// what is being recorded).
    private var recording: (text: String, symbol: String) {
        if !recordsPlaying { return ("In today's session", "checklist") }
        if songStatus?.status(of: model.song)?.canPlay == true {
            return ("Revisiting a song you can play", "arrow.counterclockwise")
        }
        return ("Just playing: counted as playing, not practice", "music.note")
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let practice {
            ToolbarItem(placement: .primaryAction) {
                Button("Practice This Song", systemImage: "checklist", action: practice)
                    .help("Plan today's session with this song")
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button(showsMixer ? "Hide Mixer" : "Show Mixer", systemImage: "slider.vertical.3") {
                showsMixer.toggle()
            }
        }
    }

    /// "Original", or "Up 2 semitones" / "Down 1 semitone", for VoiceOver.
    static func spokenKey(_ shift: Int) -> String {
        guard shift != 0 else { return "Original" }
        let steps = abs(shift) == 1 ? "1 semitone" : "\(abs(shift)) semitones"
        return (shift > 0 ? "Up " : "Down ") + steps
    }

    private var subtitle: String {
        guard let bpm = model.song.info.tempoBPM else { return "" }
        return "\(Int(bpm.rounded())) BPM"
    }

    /// Follows the play position on every display frame while playing.
    private func followPlayback() async {
        while model.isPlaying, !Task.isCancelled {
            model.refreshPosition()
            try? await Task.sleep(for: .milliseconds(33))
        }
        model.refreshPosition()
    }

    /// "2 hr 10 min practiced, 35 min just playing, back 2 times since you could play it".
    static func describe(_ time: SongTime) -> String {
        func span(_ seconds: Double) -> String {
            Duration.seconds((seconds / 60).rounded() * 60).formatted(
                .units(allowed: [.hours, .minutes], width: .abbreviated))
        }
        var parts = [
            "\(span(time.practiceSeconds)) practiced", "\(span(time.playingSeconds)) just playing",
        ]
        if time.revisits > 0 {
            parts.append(
                "back \(time.revisits) \(time.revisits == 1 ? "time" : "times") since you could play it"
            )
        }
        return parts.joined(separator: ", ")
    }
}

/// Where the person is with a song. The four choices side by side when there
/// is room; otherwise the status and a Change button, so the player can get
/// narrow enough to leave room for the mixer.
private struct StatusControl: View {
    let model: SongStatusModel
    let song: Song
    @State private var isChoosing = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            picker.pickerStyle(.segmented).fixedSize()
            picker.pickerStyle(.segmented).controlSize(.small).fixedSize()
            HStack {
                Text(model.status(of: song).map(SongStatusModel.title) ?? "Not sorted yet")
                Button("Change…") { isChoosing = true }
                    .popover(isPresented: $isChoosing) {
                        picker.pickerStyle(.radioGroup).padding(12)
                    }
            }
        }
        // No minimum width of its own: otherwise the variant it picks sets
        // the player's minimum width, the split view resizes the player to
        // fit, the variant flips back, and AppKit stops the loop by
        // throwing (seen with the mixer open on CI's 1024-point screen).
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private var picker: some View {
        Picker(
            "Status",
            selection: Binding(
                get: { model.status(of: song) },
                set: { if let status = $0 { model.set(status, for: song) } })
        ) {
            ForEach(SongProgress.Status.allCases, id: \.self) { status in
                Text(SongStatusModel.title(status)).tag(Optional(status))
            }
        }
        .labelsHidden()
    }
}

/// The takes recorded along with the song: each heard or not, or deleted.
/// A take plays at the speed it was recorded at.
private struct TakesList: View {
    let model: PlayerModel

    var body: some View {
        if let problem = model.recordingProblem {
            Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        }
        if !model.takes.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(model.takes.enumerated()), id: \.element.take.id) { index, kept in
                    HStack {
                        Toggle(
                            model.describe(kept, number: index + 1),
                            isOn: Binding(
                                get: { kept.isHeard },
                                set: { model.setHeard($0, take: kept.take.id) }))
                        Button("Delete Take \(index + 1)", systemImage: "trash") {
                            model.deleteTake(kept.take.id)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Takes")
        }
    }
}
