import AppKit
import Journal
import Library
import Metronome
import SwiftUI

/// What a window does for its session on every screen: the Session menu's
/// target, the clock ticking, the summary when it ends, the song paused and
/// goals checked first, and Focus kept to the session's screen.
struct SessionPresentation: ViewModifier {
    let flow: SessionFlow
    let today: TodayModel
    let person: Person?
    let player: PlayerModel?
    /// The library's songs, where the summary finds the session's song.
    let songs: [Song]
    @Binding var selection: SidebarItem?
    /// Whether a row is still there to return to (a song may be gone).
    let exists: (SidebarItem) -> Bool
    @Environment(MetronomeModel.self) private var metronome

    /// The session and the click heard, which a new session or a change
    /// of either hands to the session.
    private struct ClickHeard: Equatable {
        let session: ObjectIdentifier?
        let click: TempoHeard.Click?
    }

    /// The session and the capo on the person's guitar, which a new
    /// session or a change of either hands to the session.
    private struct YourCapo: Equatable {
        let session: ObjectIdentifier?
        let fret: Int?
    }

    /// The capo on the person's guitar, while the player shows the
    /// session's song in standard tuning: the chord step's shapes are a
    /// standard-tuned guitar's.
    private var capoOnYourGuitar: Int? {
        guard let player, player.song.relativePath == flow.session?.songPath,
            player.yourTuning == .standard
        else { return nil }
        return player.yourCapo
    }

    /// The click heard (``Click/heard``).
    private var clickHeard: TempoHeard.Click? {
        Click(metronome: metronome, focused: player).heard
    }

    func body(content: Content) -> some View {
        content
            .focusedSceneValue(\.session, flow.session)
            .task(id: flow.session.map(ObjectIdentifier.init)) { await flow.keepTime() }
            .modifier(FollowsTheStepsTempo(flow: flow))
            // Reps away from the song are played to the tempo heard.
            .task(
                id: ClickHeard(session: flow.session.map(ObjectIdentifier.init), click: clickHeard)
            ) {
                flow.session?.tempoHeard.hear(clickHeard)
            }
            .onChange(
                of: YourCapo(
                    session: flow.session.map(ObjectIdentifier.init), fret: capoOnYourGuitar),
                initial: true
            ) { _, capo in
                flow.session?.capoOnYourGuitar = capo.fret
            }
            .onChange(of: flow.session?.isEnded == true) { _, isEnded in
                if isEnded { sessionEnded() }
            }
            .sheet(
                isPresented: Binding(
                    get: { flow.session?.isEnded == true }, set: { _ in })
            ) {
                if let session = flow.session {
                    // From the library, not the player: the session may end
                    // on a step or a screen that doesn't show its song.
                    SessionSavedSheet(
                        model: session,
                        song: songs.first { $0.relativePath == session.record.songPath }
                    ) { close() }
                }
            }
            .modifier(SessionQuestions(flow: flow))
            .modifier(KeepsWhatWasPracticed(flow: flow))
            .modifier(FollowsWhatCanPlay(flow: flow, songs: songs))
            .modifier(ShowsTheStepsPlayer(flow: flow, player: player))
            .modifier(LoadsTheLeftOffTempo(flow: flow, player: player))
            // Focus belongs to the session's screen: turning it on goes
            // there, and leaving the screen turns it off. So do Choose
            // Scale… and Choose Changes…: from the Session menu on another
            // screen, the sheet opens over the step, not when it's next seen.
            .onChange(of: showsOnTheSessionsScreen) { _, shows in
                if shows, selection != .today { selection = .today }
            }
            .onChange(of: selection) { _, selection in
                if selection != .today {
                    flow.session?.isFocused = false
                    flow.leftToday()
                }
            }
    }

    /// Whether focus, or a step's Choose Scale, Choose Changes or Choose
    /// Part, is on: each shows on the session's screen.
    private var showsOnTheSessionsScreen: Bool {
        guard let session = flow.session else { return false }
        return session.isFocused || session.stepScales?.isChoosing == true
            || session.isChoosingChanges || session.isChoosingPart
    }

    /// The song stops under the summary, and goals this session met count
    /// before it shows.
    private func sessionEnded() {
        if let player, player.isPlaying, player.song.relativePath == flow.session?.songPath {
            player.togglePlay()
        }
        today.refresh(for: person)
    }

    private func close() {
        let origin = flow.close(today: today)
        today.length = .unchosen
        today.refresh(for: person)
        selection = exists(origin) ? origin : .today
    }
}

/// The questions a session asks: whether to stop, and why it didn't start.
private struct SessionQuestions: ViewModifier {
    let flow: SessionFlow

    func body(content: Content) -> some View {
        content
            .alert(
                "Stop the session?",
                isPresented: Binding(
                    get: { flow.session?.isAskingToStop == true },
                    set: {
                        if !$0, flow.session?.isAskingToStop == true { flow.session?.cancelStop() }
                    })
            ) {
                Button("Stop") { flow.session?.stop() }
                    .keyboardShortcut(.defaultAction)
                Button("Keep Practicing", role: .cancel) { flow.session?.cancelStop() }
            } message: {
                Text("What you practiced is kept.")
            }
            .alert(
                "The Session Didn't Start",
                isPresented: Binding(
                    get: { flow.problem != nil }, set: { if !$0 { flow.problem = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(flow.problem ?? "")
            }
    }
}

/// Quitting, closing the window, removing the person or the Mac sleeping
/// never loses what was practiced.
private struct KeepsWhatWasPracticed: ViewModifier {
    let flow: SessionFlow

    func body(content: Content) -> some View {
        content
            .onReceive(
                NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            ) { _ in flow.interrupt() }
            .onReceive(
                NSWorkspace.shared.notificationCenter.publisher(
                    for: NSWorkspace.willSleepNotification)
            ) { _ in flow.session?.macWillSleep() }
            .onReceive(NotificationCenter.default.publisher(for: .personWillBeRemoved)) { note in
                (note.object as? UUID).map(flow.personWillBeRemoved)
            }
            .onDisappear { flow.interrupt() }
    }
}

/// A step's tempo changing within it, as its scale's gate part moves on
/// or the click comes in place of its song, is told to the session for
/// the metronome; a step beginning, and the session's end, the session
/// tells it itself, as a step at the last one's tempo changes nothing
/// here.
private struct FollowsTheStepsTempo: ViewModifier {
    let flow: SessionFlow

    /// The session, its step (none once ended), and the step's tempo.
    private struct StepTempo: Equatable {
        let session: ObjectIdentifier?
        let step: Int?
        let bpm: Int?
    }

    private var stepTempo: StepTempo {
        let session = flow.session
        return StepTempo(
            session: session.map(ObjectIdentifier.init),
            step: session.flatMap { $0.isEnded ? nil : $0.index }, bpm: session?.clickTempo)
    }

    func body(content: Content) -> some View {
        content.onChange(of: stepTempo) { before, now in
            guard now.session == before.session, now.step == before.step, now.step != nil else {
                return
            }
            flow.session?.stepTempoChanged()
        }
    }
}

/// The session knows which of the library's songs can play on every
/// screen, not only its own: a pedal's Clean on another marks no run of a
/// song whose tracks were deleted there.
private struct FollowsWhatCanPlay: ViewModifier {
    let flow: SessionFlow
    let songs: [Song]

    func body(content: Content) -> some View {
        content.onChange(of: songs) { _, songs in
            flow.session?.songsPlayable.libraryChanged(
                playable: Set(songs.filter(\.isPlayable).map(\.relativePath)))
        }
    }
}

/// The session knows what shows its step's song on every screen: the
/// window's player while it shows that song, as it plays it, or none. A
/// run marked anywhere is credited from it, a new session's too.
private struct ShowsTheStepsPlayer: ViewModifier {
    let flow: SessionFlow
    let player: PlayerModel?

    /// The session, the player showing its step's song, and how it plays
    /// it: a change of any is told to the session.
    private struct Shown: Equatable {
        let session: ObjectIdentifier?
        let player: ObjectIdentifier?
        let playing: HowPlayed?
    }

    /// The window's player, while it shows the song the session's step
    /// plays.
    private var stepsPlayer: PlayerModel? {
        guard let player, player.song.relativePath == flow.session?.stepSong?.path else {
            return nil
        }
        return player
    }

    private var shown: Shown {
        Shown(
            session: flow.session.map(ObjectIdentifier.init),
            player: stepsPlayer.map(ObjectIdentifier.init),
            playing: stepsPlayer.map(HowPlayed.init(showing:)))
    }

    func body(content: Content) -> some View {
        content.onChange(of: shown, initial: true) {
            if let stepsPlayer {
                flow.session?.playerShows(stepsPlayer, playing: HowPlayed(showing: stepsPlayer))
            } else {
                flow.session?.noPlayerShows()
            }
        }
    }
}

/// The cold run asks for the tempo the song was left off at, which is
/// what it tests, and so does a play-through of another song: the song is
/// set to it as the step begins, once the player knows the song's tempo,
/// rather than left for a button to do. Once a step (``StepSetUps``),
/// so a tempo the person sets after it stays, also on coming back to the
/// song from another screen or to the step from another.
private struct LoadsTheLeftOffTempo: ViewModifier {
    let flow: SessionFlow
    let player: PlayerModel?

    /// The step, the tempo asked for, and whether the player can set the
    /// step's song to it.
    private struct LeftOff: Equatable {
        let step: Int?
        let bpm: Int?
        let canSet: Bool
    }

    private var leftOff: LeftOff {
        guard let player, let session = flow.session,
            player.song.relativePath == session.stepSong?.path,
            let fullSpeed = player.song.info.fullSpeedBPM,
            // On every step, the left-off tempo waits until the session
            // knows this player's full speed: a play-through's is kept under
            // it.
            session.songPlaying.fullSpeedBPM == fullSpeed
        else {
            return LeftOff(step: flow.session?.index, bpm: flow.session?.leftOffBPM, canSet: false)
        }
        return LeftOff(step: session.index, bpm: session.leftOffBPM, canSet: true)
    }

    func body(content: Content) -> some View {
        content.onChange(of: leftOff, initial: true) { _, leftOff in
            guard leftOff.canSet, let player, let session = flow.session,
                let bpm = session.takeLeftOffTempo()
            else { return }
            player.play(atBPM: bpm)
            session.forgetPlayed(on: player)
        }
    }
}
