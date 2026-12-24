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
    /// The window's width, which sets a session's forms.
    @State private var window: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            // As wide as the window offers, read here rather than from
            // the bar, which a part past its floor would widen, feeding
            // the forms its own overflow.
            Color.clear
                .frame(height: 0)
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { window = $0 }
            bar
        }
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Player and session")
        .accessibilityIdentifier("PlayerBar")
        // Here, under every screen, as a run is marked from any of them.
        .task(id: session?.runThrough?.phase) { await session?.openAnswers() }
        // The guitar's level for the rig's meter, read here rather than in
        // the meter, which the display's forms hold a copy of each.
        .task(id: rig.isPlaying) {
            while rig.isPlaying, !Task.isCancelled {
                rig.poll()
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }
}

extension PlayerBar {
    /// The room at the bar's ends.
    private static let margin: CGFloat = 16

    /// The bar's parts. Where the bar is narrow, the click gives way
    /// first, down to its button, or in a step with a tempo of its own
    /// to the tempo between − and +; then the display's lines, each to
    /// its longest form that fits. Without a session the song's volume
    /// gives way next, to a button that opens it, then the rig, to a
    /// button that opens it: until all of them have, a song's name is
    /// cut short only past 160 points (``BarDisplay``). In a session the
    /// window's width alone decides, alike on every step
    /// (``SessionForms``): the song's volume, then Stop's and Next Step's
    /// words, then the rig's level; then the title is cut, and last a
    /// step's own tempo goes. The rest of the transport never gives way,
    /// nor does the rig's button in a session, at the bar's end
    /// (``BarLayout``).
    private var bar: some View {
        BarLayout(spacing: 14, volume: volumeRule) {
            Transport(
                player: player, keepsTheVolume: session?.songID != nil, step: session?.index
            )
            .barPart(.volume)
            ClickControls(player: player, stepsTempo: forms.stepsTempo)
                .barPart(.click)
            display
                .barPart(.display)
            if session != nil, rig.isPlaying {
                RigInASession(
                    rig: rig, player: player, showsLevel: forms.showsLevel, showPlay: showPlay)
            } else if session != nil, case .stoppedByItself(let problem) = rig.state {
                AmpStoppedInASession(rig: rig, problem: problem, showPlay: showPlay)
            }
        }
        .padding(.horizontal, Self.margin)
        .padding(.vertical, 8)
    }

    /// The session's forms at this window's width, the rig on or off.
    private var forms: SessionForms {
        SessionForms(window: window, rigOn: rigAtTheEnd)
    }

    /// Whether a session's bar ends in the rig's button, or in Amp
    /// Stopped's warning sign in its place, a button as wide.
    private var rigAtTheEnd: Bool {
        switch rig.state {
        case .playing, .stoppedByItself: true
        case .stopped, .unavailable: false
        }
    }

    /// Where the song's volume is a slider: without a session, wherever
    /// the display fits beside it; in a session, by the window's width
    /// and whether the rig is on, never by the step.
    private var volumeRule: BarLayout.VolumeRule {
        guard session != nil else { return .whereItFits }
        return forms.volumeIsASlider ? .slider : .button
    }

    /// The display with the session's controls, or a way to start one. In
    /// a session, whole wherever its lines fit in their shorter forms
    /// beside the controls in the form the window's width sets, its ideal
    /// width; else the step's title cut at its tail. Its widest is
    /// everything whole, which the click gives way to (``BarLayout``).
    @ViewBuilder
    private var display: some View {
        if let session {
            ViewThatFits(in: .horizontal) {
                NarrowestIdeal { displayWithControls(session) }
                displayCut(session)
            }
        } else {
            // The rig's controls where they fit whole beside the display
            // at its ideal, a song's name whole up to 160 points: the
            // display stretches and would take their room.
            ViewThatFits(in: .horizontal) {
                displayBesideStart { rigPart.fixedSize() }
                displayBesideStart { rigPart }
            }
        }
    }

    /// The display beside the session's controls, in the form the
    /// window's width sets; the display's lines take the room left, each
    /// in its longest form that fits.
    private func displayWithControls(_ session: SessionModel) -> some View {
        HStack(spacing: 14) {
            BarDisplay(player: player, session: session)
            SessionControls(session: session, fit: forms.controls, startSession: startSession)
        }
    }

    /// The bar's last resort: the step's title cut at its tail, the
    /// session's controls as they were.
    private func displayCut(_ session: SessionModel) -> some View {
        HStack(spacing: 14) {
            BarDisplay(player: player, session: session, fit: .titleCut)
            SessionControls(session: session, fit: forms.controls, startSession: startSession)
        }
    }

    /// The display, the rig `rig` lays out, and Start a Session….
    private func displayBesideStart(@ViewBuilder rig: () -> some View) -> some View {
        HStack(spacing: 14) {
            BarDisplay(player: player, session: nil)
            HStack(spacing: 14) {
                rig()
                SessionControls(session: nil, startSession: startSession)
                    .fixedSize()
            }
            // At the bar's end, as in a session, over the rig and Start a
            // Session…, cut short rather than over the display.
            .overlay(alignment: .topTrailing) {
                if self.rig.isPlaying { UpcomingRig(rig: self.rig, player: player) }
            }
        }
    }

    /// The rig's controls while it plays, or Amp Stopped in their place
    /// where it stopped by itself.
    @ViewBuilder
    private var rigPart: some View {
        if rig.isPlaying {
            RigOn(rig: rig, showPlay: showPlay)
        } else if case .stoppedByItself(let problem) = rig.state {
            AmpStopped(rig: rig, problem: problem, showPlay: showPlay)
        }
    }
}

/// How far a session's controls and display give way: the controls by
/// the window's width (``SessionForms``), each case giving up one thing
/// more than the one before, in the order a person in a session can
/// best spare them; the display's title last, by the room the bar leaves
/// it (docs/design.md, *Bottom of every screen*). Without a session the
/// display cuts a song's name short instead.
enum BarFit: Int, Comparable {
    /// Every word on the session's buttons.
    case whole
    /// Stop as its icon, which is understood everywhere.
    case stopIcon
    /// Next Step, the step's main action, as its icon, and on the last
    /// step Finish and Save as Finish, never a lone checkmark.
    case nextIcon
    /// The display's title cut at its tail, as much as the bar needs,
    /// once nothing else can give way; never its clock.
    case titleCut

    static func < (lhs: BarFit, rhs: BarFit) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// What a session's bar shows at a window's width, the rig on or off,
/// the same on every step, so stepping never changes a form or moves a
/// control under the pointer (docs/design.md, *Bottom of every screen*).
/// As the window narrows, the song's volume gives way to its button
/// first, as it is set once and stays in reach; then Stop's words, then
/// Next Step's, which a person reads on every step; then the rig's
/// level, a glance that stays a click away under the rig's button. Then
/// the step's title is cut, as the page above shows it whole, and last
/// a step's own tempo, the step's exercise, goes to the click's button,
/// which says it. A step with a tempo has a short title, narrower than
/// its clock, so the cut frees it no room, and the tempo goes where it
/// would have with the title whole. Each width is the narrowest window
/// where every step fits the form, measured from this file's previews:
/// a session with a song open, on every kind of step, each step's time
/// laid out as past it. The widths hold without a song too, so one
/// opened in a session changes none of them.
private struct SessionForms {
    /// Whether the song's volume is its slider, never its button.
    let volumeIsASlider: Bool
    /// The session's buttons' words.
    let controls: BarFit
    /// Whether the rig's level shows beside its button.
    let showsLevel: Bool
    /// Whether a step's own tempo shows between − and +.
    let stepsTempo: ClickControls.StepsTempo

    init(window: CGFloat, rigOn: Bool) {
        let from = rigOn ? Self.withTheRig : Self.withoutTheRig
        volumeIsASlider = window >= from.volumeSlider
        if window >= from.stopsWords {
            controls = .whole
        } else if window >= from.nextStepsWords {
            controls = .stopIcon
        } else {
            controls = .nextIcon
        }
        showsLevel = window >= Self.levelFrom
        stepsTempo = window >= from.stepsTempo ? .kept : .given
    }

    /// The narrowest windows that give each form room on every step.
    private struct Widths {
        /// The song's volume as a slider, beside Stop's and Next Step's
        /// words.
        let volumeSlider: CGFloat
        /// Stop's words, beside the volume's button.
        let stopsWords: CGFloat
        /// Next Step's words, beside the volume's button and Stop's icon.
        let nextStepsWords: CGFloat
        /// A step's own tempo between − and +, beside the session's
        /// buttons as icons, the title cut, and with the rig on, its
        /// button alone.
        let stepsTempo: CGFloat
    }

    private static let withoutTheRig = Widths(
        volumeSlider: 1051, stopsWords: 950, nextStepsWords: 913, stepsTempo: 854)
    /// With the rig on, its button at the bar's end, and its level beside
    /// it in every form but the step's tempo's.
    private static let withTheRig = Widths(
        volumeSlider: 1157, stopsWords: 1056, nextStepsWords: 1019, stepsTempo: 912)

    /// The rig's level beside its button, with the session's buttons as
    /// icons, the title whole and a step's tempo between − and +.
    private static let levelFrom: CGFloat = 960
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

#Preview("The amp stopped by itself, the narrowest window") {
    PlayerBar(
        player: .preview(), session: nil,
        rig: PlayModel(
            journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(), offline: true,
            state: .stoppedByItself(.devicesChanged)),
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

#Preview("The rig on, nothing playing and a long title, the narrowest window") {
    let library = PreviewLibrary.practiced()
    return VStack(alignment: .leading, spacing: 12) {
        PlayerBar(
            player: nil, session: nil, rig: rig(on: true, in: library),
            startSession: {}, showPlay: {}
        )
        PlayerBar(
            player: .preview(PreviewLibrary.longTitleSong), session: nil,
            rig: rig(on: true, in: library), startSession: {}, showPlay: {}
        )
    }
    .frame(width: 760)
    .environment(MetronomeModel(offline: true))
}

#Preview("The rig on, the song coming to a rig change, at four widths") {
    let library = PreviewLibrary.practiced()
    let player = PlayerModel.preview(playback: .playing(.take(.playing(0))))
    // Five seconds before the solo, which plays on rig B, renamed long.
    player.seek(toSeconds: 151.5)
    let rig = rig(on: true, in: library)
    rig.slot = 1
    rig.rig.name = "High-gain lead"
    rig.slot = 0
    return VStack(alignment: .leading, spacing: 24) {
        ForEach([760.0, 922, 1024, 1200], id: \.self) { width in
            PlayerBar(player: player, session: nil, rig: rig, startSession: {}, showPlay: {})
                .frame(width: width)
        }
    }
    .padding(.top, 24)
    .environment(MetronomeModel(offline: true))
}

#Preview("The rig on, nothing playing, at four widths") {
    barsOutsideASession(playing: nil)
}

#Preview("The rig on, a song loading, then one that can't play, at four widths") {
    VStack(alignment: .leading, spacing: 24) {
        barsOutsideASession(playing: .previewLoading())
        barsOutsideASession(playing: .failed(PreviewLibrary.typicalSong, .tracksUnreadable))
    }
}

#Preview("The rig on, a song playing, at four widths") {
    barsOutsideASession(playing: .preview(playback: .playing(.take(.playing(0)))))
}

#Preview("The rig on, a long title playing, at four widths") {
    barsOutsideASession(
        playing: .preview(PreviewLibrary.longTitleSong, playback: .playing(.take(.playing(0)))))
}

#Preview("A scale step, no song open, at four widths") {
    let metronome = MetronomeModel(offline: true)
    metronome.sessionStepBegan(tempo: 80)
    return barsInASession(atStep: 4, player: nil, metronome: metronome)
}

#Preview("A scale step beside a song, at four widths") {
    let metronome = MetronomeModel(offline: true)
    metronome.sessionStepBegan(tempo: 80)
    return barsInASession(
        atStep: 4, player: songWithBeats(for: "a scale step"), metronome: metronome)
}

#Preview("A scale step beside a song, the rig on, at four widths") {
    let metronome = MetronomeModel(offline: true)
    metronome.sessionStepBegan(tempo: 80)
    return barsInASession(
        atStep: 4, player: songWithBeats(for: "a scale step, the rig on"), metronome: metronome,
        rig: .playing)
}

#Preview("A scale step beside a song, the amp stopped by itself, at four widths") {
    let metronome = MetronomeModel(offline: true)
    metronome.sessionStepBegan(tempo: 80)
    return barsInASession(
        atStep: 4, player: songWithBeats(for: "a scale step, the amp stopped"),
        metronome: metronome, rig: .stoppedByItself(.devicesChanged))
}

#Preview("Tune, no song open, at four widths") {
    barsInASession(atStep: 1, player: nil)
}

#Preview("Tune after practice began, at four widths") {
    let library = PreviewLibrary.practiced()
    let flow = SessionFlow.preview(
        library, minutes: 60, song: PreviewLibrary.typicalSong,
        drills: [.warmUp, .scale, .changes], startedAt: .now.addingTimeInterval(-840))
    if let session = flow.session {
        session.go(
            to: session.kinds.firstIndex(of: .warmUp) ?? 0, at: .now.addingTimeInterval(-800))
        session.go(to: session.kinds.firstIndex(of: .tune) ?? 0)
    }
    return VStack(alignment: .leading, spacing: 12) {
        ForEach([760.0, 922, 1024, 1200], id: \.self) { width in
            PlayerBar(
                player: nil, session: flow.session, rig: rig(on: false, in: library),
                startSession: {}, showPlay: {}
            )
            .frame(width: width)
        }
    }
    .environment(MetronomeModel(offline: true))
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

#Preview("The last step with the rig on, at four widths") {
    barsInASession(atStep: 13, player: songWithBeats(for: "the rig on"), rig: .playing)
}

#Preview("The last step with the rig on, past its time, at four widths") {
    barsInASession(
        atStep: 13, player: songWithBeats(for: "past its time"), rig: .playing, secondsOn: 192)
}

/// The bar in a sixty-minute session, on its step `number`, as wide as
/// the narrowest window, the window a 1024-point screen opens (nine
/// tenths of it), that screen, and the window as designed; `player`'s
/// song open, the click `metronome` holds, the rig in `rigState`, and
/// shown `secondsOn` into the step.
@MainActor
private func barsInASession(
    atStep number: Int, player: PlayerModel?,
    metronome: MetronomeModel = MetronomeModel(offline: true),
    rig rigState: PlayModel.State = .stopped, secondsOn: TimeInterval = 0
) -> some View {
    let library = PreviewLibrary.practiced()
    let flow = SessionFlow.preview(
        library, minutes: 60, song: player?.song ?? PreviewLibrary.typicalSong,
        drills: [.warmUp, .scale, .changes])
    let session = flow.session
    for _ in 1..<number { session?.next() }
    session?.showForPreview(secondsOn: secondsOn)
    return VStack(alignment: .leading, spacing: 12) {
        ForEach([760.0, 922, 1024, 1200], id: \.self) { width in
            PlayerBar(
                player: player, session: session, rig: rig(rigState, in: library),
                startSession: {}, showPlay: {}
            )
            .frame(width: width)
        }
    }
    .environment(metronome)
}

/// The bar with no session, the rig on and `player`'s song playing, or
/// nothing, as wide as the narrowest window, the window a 1024-point screen opens,
/// that screen, and the window as designed.
@MainActor
private func barsOutsideASession(playing player: PlayerModel?) -> some View {
    let rig = rig(on: true, in: PreviewLibrary.practiced())
    return VStack(alignment: .leading, spacing: 12) {
        ForEach([760.0, 922, 1024, 1200], id: \.self) { width in
            PlayerBar(player: player, session: nil, rig: rig, startSession: {}, showPlay: {})
                .frame(width: width)
        }
    }
    .environment(MetronomeModel(offline: true))
}

/// Play, offline, playing if `on`.
@MainActor
private func rig(on: Bool, in library: PreviewLibrary) -> PlayModel {
    let rig = PlayModel(journal: library.journal, problems: LibraryProblems(), offline: true)
    if on { rig.toggle() }
    return rig
}

/// Play, offline, in `state`: started where it plays, else shown so with
/// nothing started.
@MainActor
private func rig(_ state: PlayModel.State, in library: PreviewLibrary) -> PlayModel {
    guard state != .playing else { return rig(on: true, in: library) }
    return PlayModel(
        journal: library.journal, problems: LibraryProblems(), offline: true, state: state)
}

/// The sample song, its beats found, in a folder of its own, `preview`'s.
@MainActor
private func songWithBeats(for preview: String) -> PlayerModel {
    let player = PlayerModel.preview(withFilesIn: "Player Bar, \(preview)")
    player.beatSearch = .found
    player.foundBeatsBPM = player.song.tempo.bpm
    return player
}
