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
        HStack(spacing: 14) {
            // Room goes first to the session's and the rig's controls, then to
            // the click, which shrinks to fit; the display takes the rest.
            Transport(player: player)
            ClickControls(player: player)
                .layoutPriority(1)
            BarDisplay(player: player, session: session)
                .frame(minWidth: 160, maxWidth: .infinity)
            if rig.isPlaying {
                RigOn(rig: rig, player: player, showPlay: showPlay)
                    .layoutPriority(2)
            }
            SessionControls(session: session, startSession: startSession)
                .layoutPriority(2)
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
            ProgressView(value: Double(rig.level))
                .frame(width: 44)
                .tint(rig.level > 0.9 ? .yellow : .green)
                .accessibilityLabel("Guitar input level")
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
        .task(id: rig.isPlaying) {
            while rig.isPlaying, !Task.isCancelled {
                rig.poll()
                try? await Task.sleep(for: .milliseconds(50))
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

#Preview("A scale step, as wide as a window on a 1024-point screen") {
    let metronome = MetronomeModel(offline: true)
    metronome.sessionStepBegan(tempo: 80)
    return barInASession(player: nil, metronome: metronome, width: 922)
}

#Preview("A song's click in a session, as wide as a 1024-point screen") {
    let player = PlayerModel.preview(withFilesIn: "Player Bar, a song's click in a session")
    player.beatSearch = .found
    player.foundBeatsBPM = player.song.tempo.bpm
    return barInASession(player: player, metronome: MetronomeModel(offline: true), width: 1024)
}

/// The bar `width` wide in a session's scale step, its controls beside
/// the click `metronome` holds, with `player`'s song open.
@MainActor
private func barInASession(
    player: PlayerModel?, metronome: MetronomeModel, width: CGFloat
) -> some View {
    let library = PreviewLibrary.practiced()
    let flow = SessionFlow.preview(library, minutes: 5, song: nil, drills: [.scale])
    return PlayerBar(
        player: player, session: flow.session,
        rig: PlayModel(journal: library.journal, problems: LibraryProblems(), offline: true),
        startSession: {}, showPlay: {}
    )
    .environment(metronome)
    .frame(width: width)
}
