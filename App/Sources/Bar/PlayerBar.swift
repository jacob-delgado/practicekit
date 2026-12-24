import Library
import Practice
import SwiftUI

/// The player and session bar along the bottom of the window (docs/design.md,
/// *Bottom of every screen*; the approved design's iTunes-style bar): the
/// song's transport, a display of what is playing or which step is on, and
/// the session's controls, or a way to start one.
struct PlayerBar: View {
    let player: PlayerModel?
    let session: SessionModel?
    let rig: PlayModel
    let startSession: () -> Void
    let showPlay: () -> Void

    var body: some View {
        // Where the bar is narrow, the click gives way first, down to its
        // button; then the display's lines, each to its longest form that
        // fits, and the session's controls, a word at a time (``BarFit``).
        // The transport and the rig never do.
        BarLayout(spacing: 14) {
            Transport(player: player)
            ClickControls(player: player)
                .barPart(.click)
            display
                .barPart(.display)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Player and session")
        .accessibilityIdentifier("PlayerBar")
        // Here, under every screen, as a run is marked from any of them.
        .task(id: session?.runThrough?.phase) { await session?.openAnswers() }
        // The guitar's level for the rig's meter, read here rather than in
        // the meter, which the display's fits hold a copy of each.
        .task(id: rig.isPlaying) {
            while rig.isPlaying, !Task.isCancelled {
                rig.poll()
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }
}

extension PlayerBar {
    /// The display with the session's controls, or a way to start one. In
    /// a session, the first of these fits: everything whole, which the
    /// click gives way to; then each fit in turn wherever its display fits
    /// with its lines in their shorter forms, each line laid out in its
    /// longest form that fits the room it's given.
    @ViewBuilder
    private var display: some View {
        if session == nil {
            displayWithControls(.whole)
        } else {
            ViewThatFits(in: .horizontal) {
                displayWithControls(.whole)
                ForEach(BarFit.allCases, id: \.self) { fit in
                    NarrowestIdeal { displayWithControls(fit) }
                }
            }
        }
    }

    private func displayWithControls(_ fit: BarFit) -> some View {
        HStack(spacing: 14) {
            BarDisplay(player: player, session: session, fit: fit)
            if rig.isPlaying {
                RigOn(rig: rig, player: player, showPlay: showPlay)
            }
            SessionControls(session: session, fit: fit, startSession: startSession)
        }
    }
}

/// How far a session's bar gives way once the click is down to its
/// button and the display's lines to their shorter forms, the step's
/// name and its time alone: each case gives up one thing more than the
/// one before, in the order a person in a session can best spare them
/// (docs/design.md, *Bottom of every screen*). Without a session the
/// display cuts a song's name short instead.
enum BarFit: Int, CaseIterable, Comparable {
    /// Every word on the session's buttons.
    case whole
    /// Stop as its icon, which is understood everywhere.
    case stopIcon
    /// Finish and Save, on the last step, as Finish.
    case finish
    /// Next Step, the step's main action, as its icon.
    case nextIcon
    /// The display's lines cut at their tails, as much as the bar needs.
    case linesCut

    static func < (lhs: BarFit, rhs: BarFit) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// Back to the loop's start, play or pause, stop.
private struct Transport: View {
    let player: PlayerModel?

    var body: some View {
        HStack(spacing: 6) {
            Button("Back to Loop Start", systemImage: "backward.end.fill") {
                player?.seek(toSeconds: player?.loop?.lowerBound ?? 0)
            }
            Button(
                player?.isPlaying == true ? "Pause" : "Play",
                systemImage: player?.isPlaying == true ? "pause.fill" : "play.fill"
            ) {
                player?.togglePlay()
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            // "Stop the Song", so it is never mistaken for the session's Stop.
            Button("Stop the Song", systemImage: "stop.fill") {
                if player?.isPlaying == true { player?.togglePlay() }
                player?.seek(toSeconds: player?.loop?.lowerBound ?? 0)
            }
            // The song against the guitar, without opening the mixer.
            if let player {
                // A speaker at each end says what it sets, as the system's
                // volume slider does: beside the slider, not its value
                // labels, which macOS makes buttons with no name.
                HStack(spacing: 4) {
                    Image(systemName: "speaker.fill").accessibilityHidden(true)
                    Slider(
                        value: Binding(
                            get: { player.songVolume }, set: { player.songVolume = $0 }),
                        in: 0...1
                    ) { Text("Song volume") }
                    .labelsHidden()
                    .frame(width: 80)
                    Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
                }
                .help("The song's volume against your guitar")
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .disabled(player?.phase.isReady != true)
    }
}

/// The rig, while it is on: which one (opening Play), and Stop. It keeps
/// sounding on every screen until stopped.
private struct RigOn: View {
    let rig: PlayModel
    let player: PlayerModel?
    let showPlay: () -> Void
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: 4) {
            // The guitar's level, read here while the rig is on, whatever
            // the screen.
            // Drawn over a meter that never moves, so its level, read 20
            // times a second, doesn't lay the bar out again each time.
            ProgressView(value: Double(rig.level))
                .frame(width: 44)
                .tint(rig.level > 0.9 ? .yellow : .green)
                .accessibilityLabel("Guitar input level")
                .laidOut(as: ProgressView(value: 0).frame(width: 44))
            Button("Previous Rig", systemImage: "chevron.left") { rig.step(by: -1) }
                .labelStyle(.iconOnly)
                .help("Previous rig (⌥⌘[)")
            Button(action: showPlay) {
                Label(rig.title, systemImage: "guitars")
                    .lineLimit(1)
            }
            .help("The rig is on. Show Play.")
            Button("Next Rig", systemImage: "chevron.right") { rig.step(by: 1) }
                .labelStyle(.iconOnly)
                .help("Next rig (⌥⌘])")
            Button("Tuner", systemImage: "tuningfork") { openWindow(id: "tuner") }
                .labelStyle(.iconOnly)
                .help("Open the tuner (⇧⌘T)")
            // Named as Play's own button is: "Turn Sound Off" with My
            // Pedal's Sound, which has no amp.
            Button(rig.toggleTitle, systemImage: "stop.fill") { rig.toggle() }
                .labelStyle(.iconOnly)
                .help("\(rig.toggleTitle): stop playing your guitar through the Mac")
        }
        .overlay(alignment: .top) {
            if let next = player?.upcomingRig(current: rig.slot) {
                Text(
                    "\(next.section) coming: \(next.slot.name), \(rig.rigs[next.slot.rawValue].name)"
                )
                .font(.caption2)
                .offset(y: -14)
                .fixedSize()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rig")
    }
}

#Preview("Nothing playing") {
    PlayerBar(
        player: nil, session: nil,
        rig: PlayModel(
            journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true),
        startSession: {}, showPlay: {}
    )
    .environment(MetronomeModel(offline: true))
    .frame(width: 1000)
}

#Preview("Nothing playing, the narrowest window") {
    PlayerBar(
        player: nil, session: nil,
        rig: PlayModel(
            journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true),
        startSession: {}, showPlay: {}
    )
    .environment(MetronomeModel(offline: true))
    .frame(width: 760)
}

#Preview("A song open") {
    PlayerBar(
        player: .preview(), session: nil,
        rig: PlayModel(
            journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true),
        startSession: {}, showPlay: {}
    )
    .environment(MetronomeModel(offline: true))
    .frame(width: 1000)
}

#Preview("A long title, the narrowest window") {
    PlayerBar(
        player: .preview(PreviewLibrary.longTitleSong), session: nil,
        rig: PlayModel(
            journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true),
        startSession: {}, showPlay: {}
    )
    .environment(MetronomeModel(offline: true))
    .frame(width: 760)
}

#Preview("A scale step, no song open, at four widths") {
    let metronome = MetronomeModel(offline: true)
    metronome.sessionStepBegan(tempo: 80)
    return barsInASession(atStep: 4, player: nil, metronome: metronome)
}

#Preview("A song's step, at four widths") {
    barsInASession(atStep: 7, player: songWithBeats(for: "a song's step"))
}

#Preview("Put it back together, step 11 of 13, at four widths") {
    barsInASession(atStep: 11, player: songWithBeats(for: "step 11 of 13"))
}

#Preview("A play-through, at four widths") {
    barsInASession(atStep: 12, player: songWithBeats(for: "a play-through"))
}

#Preview("The last step, at four widths") {
    barsInASession(atStep: 13, player: songWithBeats(for: "the last step"))
}

/// The bar in a sixty-minute session, on its step `number`, as wide as
/// the narrowest window, the window a 1024-point screen opens (nine
/// tenths of it), that screen, and the window as designed; `player`'s
/// song open, and the click `metronome` holds.
@MainActor
private func barsInASession(
    atStep number: Int, player: PlayerModel?,
    metronome: MetronomeModel = MetronomeModel(offline: true)
) -> some View {
    let library = PreviewLibrary.practiced()
    let flow = SessionFlow.preview(
        library, minutes: 60, song: player?.song ?? PreviewLibrary.typicalSong,
        drills: [.warmUp, .scale, .changes])
    let session = flow.session
    for _ in 1..<number { session?.next() }
    return VStack(alignment: .leading, spacing: 12) {
        ForEach([760.0, 922, 1024, 1200], id: \.self) { width in
            PlayerBar(
                player: player, session: session,
                rig: PlayModel(
                    journal: library.journal, problems: LibraryProblems(), offline: true),
                startSession: {}, showPlay: {}
            )
            .frame(width: width)
        }
    }
    .environment(metronome)
}

/// The sample song, its beats found, in a folder of its own, `preview`'s.
@MainActor
private func songWithBeats(for preview: String) -> PlayerModel {
    let player = PlayerModel.preview(withFilesIn: "Player Bar, \(preview)")
    player.beatSearch = .found
    player.foundBeatsBPM = player.song.tempo.bpm
    return player
}
