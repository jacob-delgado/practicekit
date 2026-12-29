import AppKit
import AudioEngine
import Journal
import Metronome
import SwiftUI

extension FocusedValues {
    /// The player of the window in front, for the Playback menu.
    @Entry var player: PlayerModel?
    /// The setlist the window in front is playing through, if any.
    @Entry var setlistRun: SetlistRun?
    /// Whether the mixer shows beside the song in front; nil for a song
    /// that can't play, which has none.
    @Entry var mixerShown: Binding<Bool>?
}

/// The Playback menu. Every playback action is here with its shortcut (HIG:
/// "The menu bar"); page-turner pedals send these same keys.
struct PlaybackCommands: Commands {
    /// The metronome every window's bar shows, started and stopped with ⌘K.
    let metronome: MetronomeModel
    @FocusedValue(\.player) private var player
    @FocusedValue(\.setlistRun) private var setlistRun
    @FocusedValue(\.mixerShown) private var mixerShown
    @FocusedValue(\.theory) private var theory
    @FocusedValue(\.scaleListener) private var scaleListener
    /// The metronome, when its own window is in front.
    @FocusedValue(\.metronome) private var metronomeInFront
    @Environment(\.openWindow) private var openWindow
    /// The preferences of whoever practices: every song's loop's lead-in
    /// and rest, each unavailable while no journal is open to keep it in.
    let preferences: PreferencesModel

    /// The player in front, for a key that changes what it plays: none
    /// while a sheet (Song Tempo, Tuning…) is in front. A key the sheet
    /// has no use for passes on to this menu, which mustn't act on the
    /// song behind it: R beside Song Tempo's T mustn't start recording.
    /// Its items dim with it (HIG, *Menus*: an item that does nothing
    /// shows it's unavailable).
    private var playerWithoutASheet: PlayerModel? {
        SheetInFront.shared.isShowing ? nil : player
    }

    /// What Space plays and stops on the Theory page in front, with no
    /// song open: none in Keys, whose scale stops by its own button.
    private var theorySound: (listener: ScaleListener, scale: Hearable)? {
        guard player == nil, let scaleListener, let scale = theory?.spaceScale else { return nil }
        return (scaleListener, scale)
    }

    /// The register heard on its own in the window in front.
    private var focus: Binding<FocusBand?> {
        Binding(get: { player?.focus }, set: { playerWithoutASheet?.focus = $0 })
    }

    /// Whether the player in front shows the song's chords; changed only
    /// with no sheet over it, as the menu's other items for the song.
    private var showsChords: Binding<Bool> {
        Binding(
            get: { player?.chordLane.isShown ?? false },
            set: { playerWithoutASheet?.chordLane.isShown = $0 })
    }

    private var showsTab: Binding<Bool> {
        Binding(
            get: { player?.tabLane.isShown ?? false },
            set: { playerWithoutASheet?.tabLane.isShown = $0 })
    }

    private var showsNotes: Binding<Bool> {
        Binding(
            get: { player?.showsNotes ?? false }, set: { playerWithoutASheet?.showsNotes = $0 })
    }

    private var showsLyrics: Binding<Bool> {
        Binding(
            get: { player?.showsLyrics ?? false }, set: { playerWithoutASheet?.showsLyrics = $0 })
    }

    /// The mixer's No guitar: the guitar part off for playing it yourself.
    private var noGuitar: Binding<Bool> {
        Binding(
            get: { player?.guitarIsOff ?? false },
            set: { isOff in
                guard let player = playerWithoutASheet else { return }
                if isOff { player.turnGuitarOff() } else { player.bringGuitarBack() }
            })
    }

    /// Whether the player in front shows a lane for each stem.
    private var showsStems: Binding<Bool> {
        Binding(
            get: { player?.showsStems ?? false }, set: { playerWithoutASheet?.showsStems = $0 })
    }

    var body: some Commands {
        CommandMenu("Playback") {
            // The window in front's song, or with the Metronome window in
            // front, the song beside the click: never a second click.
            // A click that can't reach the speakers is tried again, and
            // starts if it can; else the Metronome window says why.
            let click = Click(metronome: metronome, focused: player)
            Button(clickTitle(click)) {
                if click.whyUnheard == nil {
                    click.toggle()
                } else {
                    click.startTryingAgain { openWindow(id: "metronome") }
                }
            }
            .keyboardShortcut("k", modifiers: .command)
            Button("Move Accent") { playerWithoutASheet?.moveAccent() }
                .disabled(
                    playerWithoutASheet?.hasBeats != true
                        || playerWithoutASheet?.songClick.isOn != true)
            // Dimmed at the slowest and fastest tempo a person sets, as
            // the bar's − and + are. Keyed, as a narrow bar leaves a
            // step's click only its button, and a pedal sends keys: ⌃⌘↓
            // and ⌃⌘↑, beside the song's volume's ⌘↓ and ⌘↑. Dimmed too
            // while a field types, where they move its caret, as a tempo
            // or a goal is typed beside the click.
            let tempo = click.shownMetronome?.settings.tempoBPM
            let tempos = MetronomeSettings.tempoRange
            let typing = TextFieldTyping.shared.isTyping
            Button("Click Slower") { click.shownMetronome?.nudge(-5) }
                .keyboardShortcut(.downArrow, modifiers: [.command, .control])
                .disabled(typing || tempo.map { $0 <= tempos.lowerBound } ?? true)
            Button("Click Faster") { click.shownMetronome?.nudge(5) }
                .keyboardShortcut(.upArrow, modifiers: [.command, .control])
                .disabled(typing || tempo.map { $0 >= tempos.upperBound } ?? true)
            Button("Tap Tempo") { click.shownMetronome?.tap() }
                .disabled(click.shownMetronome == nil)
            Divider()
            // One item for Space, named for what it does in the window in
            // front: the song's Play or Pause, the Theory page's sound, or
            // the Metronome window's Try Again, whose button takes Return
            // (a button takes one key). Disabled with none, so Space
            // reaches the metronome's Start in its own window. Two items
            // sharing Space would show it twice.
            Button(spaceTitle, action: space)
                .keyboardShortcut(.space, modifiers: [])
                .disabled(player == nil && theorySound == nil && clickUnheardInFront == nil)
            Button(player?.isRecording == true ? "Stop Recording" : "Record") {
                playerWithoutASheet?.toggleRecording()
            }
            .keyboardShortcut("r", modifiers: [])
            .disabled(playerWithoutASheet == nil)
            Divider()
            Button("Set Loop Start") { playerWithoutASheet?.setLoopStart() }
                .keyboardShortcut("[", modifiers: [])
                .disabled(playerWithoutASheet == nil)
            Button("Set Loop End") { playerWithoutASheet?.setLoopEnd() }
                .keyboardShortcut("]", modifiers: [])
                .disabled(playerWithoutASheet == nil)
            // A start marked with no loop yet is cleared too, as Cancel
            // beside it does.
            Button("Clear Loop") { playerWithoutASheet?.setLoop(nil) }
                .keyboardShortcut("\\", modifiers: [])
                .disabled(
                    playerWithoutASheet.map { $0.loop == nil && $0.loopMarker.markedStart == nil }
                        ?? true)
            // A beat (or a quarter second) at a time: setting an edge exactly
            // is easier by key than by dragging.
            Button("Loop Start Earlier") { playerWithoutASheet?.nudgeLoop(.start, later: false) }
                .keyboardShortcut(.leftArrow, modifiers: .option)
                .disabled(playerWithoutASheet?.loop == nil)
            Button("Loop Start Later") { playerWithoutASheet?.nudgeLoop(.start, later: true) }
                .keyboardShortcut(.rightArrow, modifiers: .option)
                .disabled(playerWithoutASheet?.loop == nil)
            Button("Loop End Earlier") { playerWithoutASheet?.nudgeLoop(.end, later: false) }
                .keyboardShortcut(.leftArrow, modifiers: [.option, .shift])
                .disabled(playerWithoutASheet?.loop == nil)
            Button("Loop End Later") { playerWithoutASheet?.nudgeLoop(.end, later: true) }
                .keyboardShortcut(.rightArrow, modifiers: [.option, .shift])
                .disabled(playerWithoutASheet?.loop == nil)
            Toggle(
                "Start Loop a Bar Early",
                isOn: Binding(
                    get: { preferences.loopLeadInBar },
                    set: { preferences.set(\.loopLeadInBar, to: $0) })
            )
            .disabled(!preferences.canChange)
            Picker(
                "Rest Between Passes",
                selection: Binding(
                    get: { preferences.loopRestSeconds },
                    set: {
                        preferences.set(\.loopRestSeconds, to: $0)
                        player?.applyLoopRest()
                    })
            ) {
                Text("None").tag(0.0)
                Text("1 Second").tag(1.0)
                Text("2 Seconds").tag(2.0)
                Text("4 Seconds").tag(4.0)
            }
            .disabled(!preferences.canChange)
            Button("Save Loop as Section…") { playerWithoutASheet?.isNamingLoop = true }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(playerWithoutASheet?.loop == nil)
            Divider()
            Button("Next Section") { playerWithoutASheet?.jumpToSection(forward: true) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                .disabled(playerWithoutASheet?.sections.all.isEmpty != false)
            Button("Previous Section") { playerWithoutASheet?.jumpToSection(forward: false) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                .disabled(playerWithoutASheet?.sections.all.isEmpty != false)
            Button("Loop Section") {
                if let player = playerWithoutASheet, let section = player.currentSection {
                    player.loop(section)
                }
            }
            .keyboardShortcut("l", modifiers: .command)
            .disabled(playerWithoutASheet?.currentSection == nil)
            Divider()
            // Escape stops it from the setlist's banner, as a dialog's
            // Cancel: in the menu, it would take Escape from a popover.
            // While the next waits, it starts; mid-song, it moves on.
            Button("Next Song in Setlist") {
                if setlistRun?.isAwaitingNext == true {
                    setlistRun?.playNextNow()
                } else {
                    setlistRun?.playNext()
                }
            }
            .disabled(setlistRun?.next == nil)
            Button("Stop Setlist") { setlistRun?.finish(pausing: player) }
                .disabled(setlistRun == nil)
            Divider()
            Button("Slower") { playerWithoutASheet?.nudgeSpeed(.slower) }
                .keyboardShortcut("-", modifiers: [])
                .disabled(playerWithoutASheet?.canNudgeSpeed(.slower) != true)
            Button("Faster") { playerWithoutASheet?.nudgeSpeed(.faster) }
                .keyboardShortcut("=", modifiers: [])
                .disabled(playerWithoutASheet?.canNudgeSpeed(.faster) != true)
            Button("Key Down") { playerWithoutASheet.map { $0.keyShift = $0.keyShift.lowered } }
                .keyboardShortcut(.downArrow, modifiers: .option)
                .disabled(playerWithoutASheet.map { $0.keyShift.lowered == $0.keyShift } != false)
            Button("Key Up") { playerWithoutASheet.map { $0.keyShift = $0.keyShift.raised } }
                .keyboardShortcut(.upArrow, modifiers: .option)
                .disabled(playerWithoutASheet.map { $0.keyShift.raised == $0.keyShift } != false)
            Button("Tuning and Capo…") { playerWithoutASheet?.isShowingTuning = true }
                .keyboardShortcut("t", modifiers: [.command, .option])
                .disabled(playerWithoutASheet == nil)
            Button("Song Tempo…") { playerWithoutASheet?.isShowingTempo = true }
                .keyboardShortcut("b", modifiers: [.command, .option])
                .disabled(playerWithoutASheet == nil)
            Divider()
            // The song against the guitar, from the keyboard: in a narrow
            // window the bar's volume is a button, which Space and Return
            // don't reach, as they play and mark runs. ⌘↑ and ⌘↓, as the
            // Mac's music players turn their volume.
            Button("Song Quieter") { playerWithoutASheet?.nudgeSongVolume(.quieter) }
                .keyboardShortcut(.downArrow, modifiers: .command)
                .disabled(playerWithoutASheet?.canNudgeSongVolume(.quieter) != true)
            Button("Song Louder") { playerWithoutASheet?.nudgeSongVolume(.louder) }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .disabled(playerWithoutASheet?.canNudgeSongVolume(.louder) != true)
            // The mixer's switch, where a pedal's key reaches it.
            Toggle("No Guitar", isOn: noGuitar)
                .keyboardShortcut("g", modifiers: [])
                .disabled(playerWithoutASheet == nil)
            Menu("Pick Out a Range") {
                Picker("Pick Out a Range", selection: focus) {
                    Text("Everything").tag(FocusBand?.none)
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
            .disabled(playerWithoutASheet == nil)
        }
        // The mixer, and the waveform's lanes and zoom, in the View menu
        // where Mac apps keep them.
        CommandGroup(after: .toolbar) {
            // ⌥⌘I, the Mac's key for an inspector.
            Button(mixerShown?.wrappedValue == true ? "Hide Mixer" : "Show Mixer") {
                mixerShown?.wrappedValue.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(mixerShown == nil)
            Divider()
            // The song's lanes, panels and zoom, dimmed under its sheets
            // as the Playback menu's items for it are.
            Toggle("Show Each Instrument", isOn: showsStems)
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(playerWithoutASheet == nil)
            Toggle("Show Chords", isOn: showsChords)
                .keyboardShortcut("c", modifiers: [.command, .control])
                .disabled(playerWithoutASheet == nil)
            Toggle("Show Tab", isOn: showsTab)
                .keyboardShortcut("t", modifiers: [.command, .control])
                .disabled(playerWithoutASheet == nil)
            Toggle("Show Notes", isOn: showsNotes)
                .keyboardShortcut("n", modifiers: [.command, .control])
                .disabled(playerWithoutASheet == nil)
            Toggle("Show Lyrics", isOn: showsLyrics)
                .keyboardShortcut("l", modifiers: [.command, .option])
                .disabled(playerWithoutASheet == nil)
            Button("Zoom In") { playerWithoutASheet?.zoomIn() }
                .keyboardShortcut("=", modifiers: .command)
                .disabled(playerWithoutASheet == nil)
            Button("Zoom Out") { playerWithoutASheet?.zoomOut() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(playerWithoutASheet == nil)
            Button("Whole Song") { playerWithoutASheet?.zoomToFit() }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(playerWithoutASheet == nil)
            Divider()
        }
    }
}

/// What Space and ⌘K do, and their items' titles.
extension PlaybackCommands {
    /// The click that can't reach the speakers, its Metronome window in
    /// front, saying why in Start's place, where Space tries again and
    /// starts it, as Start would have.
    private var clickUnheardInFront: Click? {
        guard let metronomeInFront else { return nil }
        let click = Click(metronome: metronomeInFront)
        return click.whyUnheard == nil ? nil : click
    }

    private var spaceTitle: LocalizedStringKey {
        if let player { return player.isPlaying ? "Pause" : "Play" }
        if let theorySound { return Self.title(of: theorySound.listener.sound) }
        if clickUnheardInFront != nil { return "Try the Click Again" }
        return "Play"
    }

    /// What Space does on the Theory page while `sound` plays.
    private static func title(of sound: StepSound) -> LocalizedStringKey {
        switch sound {
        case .silent: "Play Backing Chords"
        case .chords: "Stop Backing Chords"
        case .drone: "Stop the Drone"
        case .comparison, .alone: "Stop the Scale"
        }
    }

    /// Space: the song in front plays or pauses; with none, the Theory
    /// page's sound, unless a sheet is in front of it; or, in the
    /// Metronome window, a click that can't play is tried again and
    /// started, as its Try Again does.
    private func space() {
        if let player {
            player.togglePlay()
        } else if !SheetInFront.isShowingNow, let theorySound {
            theorySound.listener.playOrStop(theorySound.scale, click: metronome)
        } else if let clickUnheardInFront {
            clickUnheardInFront.startTryingAgain()
        }
    }

    /// ⌘K's item: Start or Stop, or while the click can't play, Start the
    /// Click…, which tries again and, failing, opens the Metronome window.
    private func clickTitle(_ click: Click) -> LocalizedStringKey {
        if click.whyUnheard != nil { return "Start the Click…" }
        return click.isRunning ? "Stop the Click" : "Start the Click"
    }
}
