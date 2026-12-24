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
            Display(player: player, session: session)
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

/// The display, like a music player's: what is on, how far along, and the
/// numbers a guitarist glances at.
private struct Display: View {
    let player: PlayerModel?
    let session: SessionModel?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                // Shorter whole words where the full title doesn't fit,
                // not "Step 1 of 1: So…"; VoiceOver hears it all.
                ViewThatFits(in: .horizontal) {
                    Text(title)
                    Text(shortTitle)
                }
                .font(.callout.weight(.semibold)).lineLimit(1)
                .accessibilityLabel(title)
                Strip(segments: segments)
                    .frame(height: 5)
                    .accessibilityHidden(true)
                detail
                    .font(.caption)
                    .lineLimit(1)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            Figure(value: tempo, unit: "BPM")
            Figure(value: key, unit: "key")
            if let session {
                count(session)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    /// The step's count of clean in a row: "0 clean" after a clean cold
    /// run read as the Clean not taken, so it says "0 of 5" over "in a
    /// row", which VoiceOver hears as the dots say it. Before the day's
    /// cold run is marked, the cold run in its place, as wide, as "0 of
    /// 5" read as the cold run one of the five.
    @ViewBuilder
    private func count(_ session: SessionModel) -> some View {
        let inARow = Figure(
            value: "\(session.streak) of \(session.coach.target)", unit: "in a row",
            spoken: GateCoach.count(clean: session.streak, of: session.coach.target))
        if session.coachStage == .firstRun(.cold) {
            ZStack {
                inARow.hidden().accessibilityHidden(true)
                Figure(value: "Cold", unit: "run", spoken: "Cold run")
            }
        } else {
            inARow
        }
    }

    private var title: String {
        if let session {
            return
                "Step \(session.index + 1) of \(session.kinds.count): \(session.stepTitle)"
        }
        return player?.song.name ?? "Nothing playing"
    }

    /// The title in fewer whole words: in a session, the step's alone.
    private var shortTitle: String { session?.stepTitle ?? title }

    @ViewBuilder
    private var detail: some View {
        if let session {
            // The step's time alone where both don't fit, not "Session
            // 0:01… 4:59", which reads as a range.
            let step = StepCountdown(
                remaining: session.stepRemaining, mayRunOver: session.stepMayRunOver)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    Text("Session \(StepsPanel.clock(session.elapsed)), step")
                    step
                }
                HStack(spacing: 4) {
                    Text("Step")
                    step
                }
            }
        } else if let player, player.durationSeconds > 0 {
            let position = WaveformView.clock(player.positionSeconds)
            let length = WaveformView.clock(player.durationSeconds)
            // The position alone where both don't fit, never a length cut
            // mid-number: the strip above shows how far through it is, and
            // VoiceOver, which reads the text shown, still hears the length.
            // Even digits, so the line doesn't shift as they tick.
            ViewThatFits(in: .horizontal) {
                Text("\(position) of \(length)")
                Text(position).accessibilityLabel("\(position) of \(length)")
            }
            .monospacedDigit()
        } else {
            // Fewer whole words where it doesn't fit, not "Choose a song in
            // the sidebar to…".
            ViewThatFits(in: .horizontal) {
                Text("Choose a song in the sidebar to play it here.")
                Text("Choose a song in the sidebar.")
                Text("Choose a song.")
            }
        }
    }

    /// Session steps done, on and to come; or how far the song has played.
    private var segments: [Strip.Segment] {
        if let session {
            return session.kinds.indices.map { index in
                index < session.index ? .done : index == session.index ? .current : .later
            }
        }
        guard let player, player.durationSeconds > 0 else { return [.later] }
        return [.fraction(player.positionSeconds / player.durationSeconds)]
    }

    private var tempo: String {
        guard let bpm = player?.playingTempoBPM else { return "–" }
        return "\(bpm)"
    }

    private var key: String {
        guard let player else { return "–" }
        return player.heardKey.short
    }
}

/// A number with its unit under it.
private struct Figure: View {
    let value: String
    let unit: String
    /// What VoiceOver hears, where the value and unit read otherwise.
    var spoken: String?

    var body: some View {
        let figure = VStack(spacing: 0) {
            Text(value).font(.callout.weight(.bold)).monospacedDigit()
            Text(unit).font(.caption2)
        }
        .frame(minWidth: 34)
        .accessibilityElement(children: .combine)
        if let spoken {
            figure.accessibilityLabel(spoken)
        } else {
            figure
        }
    }
}

/// A row of segments: done, current and later steps, or one bar filling.
private struct Strip: View {
    enum Segment: Equatable {
        case done, current, later
        case fraction(Double)
    }

    let segments: [Segment]

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    switch segment {
                    case .done: Capsule().fill(.tint)
                    case .current: Capsule().fill(.tint.opacity(0.5))
                    case .later: Capsule().fill(.quaternary)
                    case .fraction(let value):
                        ZStack(alignment: .leading) {
                            Capsule().fill(.quaternary)
                            Capsule().fill(.tint)
                                .frame(width: geometry.size.width * min(max(value, 0), 1))
                        }
                    }
                }
            }
        }
    }
}

/// During a session: Focus, Pause or Resume, Stop, Previous, and Next or
/// (on the last step) Finish and Save, as in the approved design. Stop is
/// always there, with its word, however narrow the window. Otherwise a way
/// to start one.
private struct SessionControls: View {
    let session: SessionModel?
    let startSession: () -> Void

    var body: some View {
        if let session {
            ViewThatFits(in: .horizontal) {
                controls(session, compact: false)
                controls(session, compact: true)
            }
        } else {
            Button("Start a Session…", action: startSession)
        }
    }

    private func controls(_ session: SessionModel, compact: Bool) -> some View {
        HStack(spacing: 6) {
            // Focus belongs to the session bar too (docs/design.md,
            // *Bottom of every screen*), not only the toolbar.
            Button(session.isFocused ? "Leave Focus" : "Focus", systemImage: "scope") {
                session.isFocused.toggle()
            }
            .labelStyle(.iconOnly)
            .help(session.isFocused ? "Leave Focus (⌘⇧F)" : "Focus (⌘⇧F)")
            Button(
                session.isPaused ? "Resume Session" : "Pause Session",
                systemImage: session.isPaused ? "play.circle" : "pause.circle"
            ) {
                session.togglePause()
            }
            .labelStyle(.iconOnly)
            .help(session.isPaused ? "Resume the session (⌥⌘P)" : "Pause the session (⌥⌘P)")
            Button {
                session.askToStop()
            } label: {
                Label("Stop", systemImage: "stop.circle").labelStyle(.titleAndIcon)
            }
            .accessibilityLabel("Stop Session")
            .help("Stop the session; what you practiced is kept (⌘.)")
            Button("Previous Step", systemImage: "chevron.backward") { session.previous() }
                .labelStyle(.iconOnly)
                .disabled(!session.canGoBack)
                .help("Previous step (⌘←)")
            if session.isOnLastStep {
                Button(compact ? "Finish" : "Finish and Save", systemImage: "checkmark") {
                    session.finish()
                }
                .labelStyle(.titleAndIcon)
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Finish and Save")
                .help("Finish the session and save it")
            } else {
                Button {
                    session.next()
                } label: {
                    if compact {
                        Label("Next Step", systemImage: "chevron.forward").labelStyle(.iconOnly)
                    } else {
                        Label("Next Step", systemImage: "chevron.forward")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!session.canGoForward)
                .help("Next step (⌘→)")
            }
        }
        .disabled(session.isEnded)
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
