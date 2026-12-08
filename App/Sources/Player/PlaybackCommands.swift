import AudioEngine
import SwiftUI

extension FocusedValues {
    /// The player of the window in front, for the Playback menu.
    @Entry var player: PlayerModel?
}

/// The Playback menu. Every playback action is here with its shortcut (HIG:
/// "The menu bar"); page-turner pedals send these same keys.
struct PlaybackCommands: Commands {
    /// The metronome every window's bar shows, started and stopped with ⌘K.
    let metronome: MetronomeModel
    @FocusedValue(\.player) private var player
    @AppStorage(PlayerModel.LoopSetting.leadIn) private var leadIn = false
    @AppStorage(PlayerModel.LoopSetting.rest) private var rest = 0.0

    /// The register heard on its own in the window in front.
    private var focus: Binding<FocusBand?> {
        Binding(get: { player?.focus }, set: { player?.focus = $0 })
    }

    /// Whether the player in front shows a lane for each stem.
    private var showsChords: Binding<Bool> {
        Binding(
            get: { player?.chordLane.isShown ?? false }, set: { player?.chordLane.isShown = $0 })
    }

    private var showsTab: Binding<Bool> {
        Binding(get: { player?.tabLane.isShown ?? false }, set: { player?.tabLane.isShown = $0 })
    }

    private var showsNotes: Binding<Bool> {
        Binding(get: { player?.showsNotes ?? false }, set: { player?.showsNotes = $0 })
    }

    private var showsLyrics: Binding<Bool> {
        Binding(get: { player?.showsLyrics ?? false }, set: { player?.showsLyrics = $0 })
    }

    private var showsStems: Binding<Bool> {
        Binding(get: { player?.showsStems ?? false }, set: { player?.showsStems = $0 })
    }

    var body: some Commands {
        CommandMenu("Playback") {
            let click = Click(metronome: metronome, player: player)
            Button(click.isRunning ? "Stop the Click" : "Start the Click") { click.toggle() }
                .keyboardShortcut("k", modifiers: .command)
            Divider()
            // Disabled with no song open, so Space reaches the metronome's
            // Start in its own window.
            Button(player?.isPlaying == true ? "Pause" : "Play") { player?.togglePlay() }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(player == nil)
            Button(player?.isRecording == true ? "Stop Recording" : "Record") {
                player?.toggleRecording()
            }
            .keyboardShortcut("r", modifiers: [])
            .disabled(player == nil)
            Divider()
            Button("Set Loop Start") { player?.setLoopStart() }
                .keyboardShortcut("[", modifiers: [])
            Button("Set Loop End") { player?.setLoopEnd() }
                .keyboardShortcut("]", modifiers: [])
            Button("Clear Loop") { player?.setLoop(nil) }
                .keyboardShortcut("\\", modifiers: [])
            // A beat (or a quarter second) at a time: setting an edge exactly
            // is easier by key than by dragging.
            Button("Loop Start Earlier") { player?.nudgeLoop(.start, later: false) }
                .keyboardShortcut(.leftArrow, modifiers: .option)
                .disabled(player?.loop == nil)
            Button("Loop Start Later") { player?.nudgeLoop(.start, later: true) }
                .keyboardShortcut(.rightArrow, modifiers: .option)
                .disabled(player?.loop == nil)
            Button("Loop End Earlier") { player?.nudgeLoop(.end, later: false) }
                .keyboardShortcut(.leftArrow, modifiers: [.option, .shift])
                .disabled(player?.loop == nil)
            Button("Loop End Later") { player?.nudgeLoop(.end, later: true) }
                .keyboardShortcut(.rightArrow, modifiers: [.option, .shift])
                .disabled(player?.loop == nil)
            Toggle("Start Loop a Bar Early", isOn: $leadIn)
            Picker(
                "Rest Between Passes",
                selection: Binding(
                    get: { rest },
                    set: {
                        rest = $0
                        player?.applyLoopRest()
                    })
            ) {
                Text("None").tag(0.0)
                Text("1 Second").tag(1.0)
                Text("2 Seconds").tag(2.0)
                Text("4 Seconds").tag(4.0)
            }
            Button("Save Loop as Section…") { player?.isNamingLoop = true }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(player?.loop == nil)
            Divider()
            Button("Next Section") { player?.jumpToSection(forward: true) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                .disabled(player?.sections.all.isEmpty != false)
            Button("Previous Section") { player?.jumpToSection(forward: false) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                .disabled(player?.sections.all.isEmpty != false)
            Button("Loop Section") {
                if let section = player?.currentSection { player?.loop(section) }
            }
            .keyboardShortcut("l", modifiers: .command)
            .disabled(player?.currentSection == nil)
            Divider()
            Button("Slower") { player?.changeSpeed(by: -0.05) }
                .keyboardShortcut("-", modifiers: [])
            Button("Faster") { player?.changeSpeed(by: 0.05) }
                .keyboardShortcut("=", modifiers: [])
            Button("Key Down") { player.map { $0.keyShift = $0.keyShift.lowered } }
                .keyboardShortcut(.downArrow, modifiers: .option)
            Button("Key Up") { player.map { $0.keyShift = $0.keyShift.raised } }
                .keyboardShortcut(.upArrow, modifiers: .option)
            Button("Tuning and Capo…") { player?.isShowingTuning = true }
                .keyboardShortcut("t", modifiers: [.command, .option])
                .disabled(player == nil)
            Button("Song Tempo…") { player?.isShowingTempo = true }
                .keyboardShortcut("b", modifiers: [.command, .option])
                .disabled(player == nil)
            Divider()
            Menu("Hear Only") {
                Picker("Hear Only", selection: focus) {
                    Text("Whole Song").tag(FocusBand?.none)
                        .keyboardShortcut("0", modifiers: [.command, .control])
                    ForEach(Array(FocusBand.allCases.enumerated()), id: \.element) { index, band in
                        Text(band.title).tag(FocusBand?.some(band))
                            .keyboardShortcut(
                                KeyEquivalent(Character("\(index + 1)")),
                                modifiers: [.command, .control])
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            .disabled(player == nil)
        }
        // The waveform: stems and zoom, in the View menu where Mac apps keep them.
        CommandGroup(after: .toolbar) {
            Toggle("Show Stems", isOn: showsStems)
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(player == nil)
            Toggle("Show Chords", isOn: showsChords)
                .keyboardShortcut("c", modifiers: [.command, .control])
                .disabled(player == nil)
            Toggle("Show Tab", isOn: showsTab)
                .keyboardShortcut("t", modifiers: [.command, .control])
                .disabled(player == nil)
            Toggle("Show Notes", isOn: showsNotes)
                .keyboardShortcut("n", modifiers: [.command, .control])
                .disabled(player == nil)
            Toggle("Show Lyrics", isOn: showsLyrics)
                .keyboardShortcut("l", modifiers: [.command, .option])
                .disabled(player == nil)
            Button("Zoom In") { player?.zoomIn() }
                .keyboardShortcut("=", modifiers: .command)
                .disabled(player == nil)
            Button("Zoom Out") { player?.zoomOut() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(player == nil)
            Button("Whole Song") { player?.zoomToFit() }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(player == nil)
            Divider()
        }
    }
}
