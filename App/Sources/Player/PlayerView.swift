import AudioEngine
import Journal
import Library
import SwiftUI
import Theory

/// The player for one song: its waveform, speed and key, with transport in
/// the toolbar and the mixer in the Inspector.
struct PlayerView: View {
    @State private var model: PlayerModel
    @State private var showsMixer = false
    @State private var renaming: SongSection?

    @Environment(SongStatusModel.self) private var songStatus: SongStatusModel?
    private let recordsPlaying: Bool
    private let practice: (() -> Void)?

    /// The player for `song`. Outside a session, playing it is recorded as
    /// just playing and `practice` (when given) plans a session with it; in
    /// a session it is practice, recorded by the session.
    init(
        song: Song, problems: LibraryProblems, recordsPlaying: Bool = true,
        guitarOff: Bool = false, loop: ClosedRange<Double>? = nil,
        learn: ((Key) -> Void)? = nil, practice: (() -> Void)? = nil
    ) {
        self.init(
            model: PlayerModel(song: song, problems: problems), recordsPlaying: recordsPlaying,
            guitarOff: guitarOff, loop: loop, learn: learn, practice: practice)
    }

    /// The player for `model`'s song, as above. A model already loaded (a
    /// preview's sample) is shown as it is.
    init(
        model: PlayerModel, recordsPlaying: Bool = true, guitarOff: Bool = false,
        loop: ClosedRange<Double>? = nil, learn: ((Key) -> Void)? = nil,
        practice: (() -> Void)? = nil
    ) {
        _model = State(initialValue: model)
        self.recordsPlaying = recordsPlaying
        self.guitarOff = guitarOff
        startLoop = loop
        self.learn = learn
        self.practice = practice
    }

    /// Opens Theory and Cards on a key ("Learn with this song").
    private let learn: ((Key) -> Void)?

    /// Opened from Play to play along: the guitar part off once it loads.
    private let guitarOff: Bool
    /// A section to loop once the song loads: today's chosen part.
    private let startLoop: ClosedRange<Double>?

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
            .modifier(SetlistPlayback(model: model))
            .modifier(TuningSheetPresenter(model: model))
            .inspector(isPresented: $showsMixer) {
                MixerInspector(model: model)
                    .inspectorColumnWidth(min: 260, ideal: 300)
            }
            .focusedSceneValue(\.player, model)
            .onChange(of: model.phase == .ready) { _, ready in
                if ready, guitarOff { model.playWithGuitarOff() }
                if ready, let startLoop { model.setLoop(startLoop) }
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
            .task(id: model.isPlaying) { songStatus?.readTime(on: model.song) }
            .onDisappear {
                model.finishRecordingOnLeaving()
                model.reportPlaying()
                model.saveNow()
            }
            .onReceive(
                NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            ) { _ in model.finishRecordingOnQuit() }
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
                        if let reached = songStatus.reached(model.song) {
                            Text(reached).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Label(recording.text, systemImage: recording.symbol)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    if let time = songStatus?.times[model.song.relativePath] {
                        Text(Self.describe(time))
                            .font(.callout)
                            .lineLimit(2)
                    }
                    if let key = model.likelyKey, let line = model.keyLine {
                        HStack {
                            Label(line, systemImage: "music.quarternote.3")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .help(
                                    model.isKeyChosen
                                        ? "The key you chose for the song."
                                        : "A guess from the song's chords and sound: it can be wrong. Correct it in the song's chord changes, under Choose Shapes."
                                )
                            if let learn {
                                // A minor key or a mode is on the circle
                                // with the major key of its notes.
                                Button("Learn This Key") { learn(key.parent) }
                                    .buttonStyle(.link)
                                    .help(
                                        "Its key on the circle of fifths, the fretboard and its cards"
                                    )
                            }
                        }
                    }
                }
            }
            if !model.sections.all.isEmpty {
                SectionStrip(model: model, renaming: $renaming)
            }
            if model.chordLane.isShown {
                ChordLaneView(model: model)
            }
            PlayerWaveform(model: model)
            HStack {
                Text(WaveformView.clock(model.positionSeconds))
                Spacer()
                if let loop = model.loop {
                    Text(
                        "Loop \(WaveformView.preciseClock(loop.lowerBound))–\(WaveformView.preciseClock(loop.upperBound))"
                    )
                    .monospacedDigit()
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
            if model.tabLane.isShown {
                TabPanel(model: model)
            }
            if model.showsNotes {
                NotesPanel(model: model)
            }
            if model.showsLyrics {
                LyricsPanel(model: model)
            }
            PlayerControls(model: model)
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

    /// The key as it sounds after `shift`: "Original", "A (up 2)" for a
    /// song in G, or "Up 2" when the song's key isn't known.
    static func shownKey(_ shift: Int, of key: ModalScale?) -> String {
        guard shift != 0 else { return "Original" }
        let direction = shift > 0 ? "up" : "down"
        guard let key else { return "\(direction.capitalized) \(abs(shift))" }
        return "\(key.shifted(by: shift).notes[0]) (\(direction) \(abs(shift)))"
    }

    /// The key for VoiceOver: "Original", "A, up 2 semitones" for a song in
    /// G, or "Down 1 semitone" when the song's key isn't known.
    static func spokenKey(_ shift: Int, of key: ModalScale?) -> String {
        guard shift != 0 else { return "Original" }
        let steps = abs(shift) == 1 ? "1 semitone" : "\(abs(shift)) semitones"
        let direction = shift > 0 ? "up" : "down"
        guard let key else { return "\(direction.capitalized) \(steps)" }
        return "\(key.shifted(by: shift).notes[0]), \(direction) \(steps)"
    }

    private var subtitle: String {
        guard let bpm = model.song.info.tempoBPM else { return "" }
        return "\(Int(bpm.rounded())) BPM"
    }

    /// Follows the play position while playing; the waveform's playhead
    /// reads it on every display frame itself.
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
        ForEach([model.recordingProblem, model.takeProblem].compactMap { $0 }, id: \.self) {
            Text($0).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        }
        if !model.takes.isEmpty || !model.unreadableTakes.isEmpty {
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
                ForEach(model.unreadableTakes, id: \.id) { listed in
                    UnreadableTakeRow(listed: listed) { model.deleteTake(listed.id) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Takes")
        }
    }
}

/// A take whose sound couldn't be read: said, with the way to delete it.
private struct UnreadableTakeRow: View {
    let listed: TakeFiles.Listed
    let delete: () -> Void

    private var recorded: String {
        listed.recordedAt.formatted(date: .abbreviated, time: .shortened)
    }

    var body: some View {
        HStack {
            Label(
                "The take from \(recorded) can't be played: its sound couldn't be read.",
                systemImage: "exclamationmark.triangle")
            Button("Delete the Take from \(recorded)", systemImage: "trash", action: delete)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
    }
}

#Preview("A song, loaded") {
    NavigationStack {
        PlayerView(model: .preview(), learn: { _ in }, practice: {})
    }
    .frame(width: 900, height: 640)
}

#Preview("A song, loaded, dark") {
    NavigationStack {
        PlayerView(model: .preview(), learn: { _ in }, practice: {})
    }
    .frame(width: 900, height: 640)
    .preferredColorScheme(.dark)
}

#Preview("A song with a long title, loaded") {
    NavigationStack {
        PlayerView(
            model: .preview(PreviewLibrary.longTitleSong), learn: { _ in }, practice: {})
    }
    .frame(width: 900, height: 640)
}

#Preview("Stems deleted") {
    NavigationStack {
        PlayerView(song: PreviewLibrary.stemsDeletedSong, problems: LibraryProblems())
    }
    .frame(width: 900, height: 640)
}

#Preview("Stems deleted, dark") {
    NavigationStack {
        PlayerView(song: PreviewLibrary.stemsDeletedSong, problems: LibraryProblems())
    }
    .frame(width: 900, height: 640)
    .preferredColorScheme(.dark)
}

#Preview("Stems that can't be read, a long title") {
    NavigationStack {
        PlayerView(song: PreviewLibrary.longTitleSong, problems: LibraryProblems())
    }
    .frame(width: 900, height: 640)
}

#Preview("Takes: nothing to record from") {
    let model = PlayerModel.preview()
    model.recordingProblem =
        "Nothing to record from. Plug in your audio interface or choose an input in System Settings > Sound."
    return TakesList(model: model)
        .frame(width: 720)
        .padding()
}
