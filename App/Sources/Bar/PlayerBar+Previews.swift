import Library
import Practice
import SwiftUI
import Theory

// The bar with the rig on and in a session, each at the narrowest
// window, the window a 1024-point screen opens, that screen and the
// window as designed: the widths its parts give way at
// (docs/design.md, *Bottom of every screen*). PlayerBar.swift keeps
// the bar's single-width previews.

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

#Preview("The rig on, a short name loading, then one that can't play, at 960 points") {
    // The width where "Can't play." and "Loading…" were cut short under a
    // name of four letters, before the lines' floor.
    let song = PreviewLibrary.typicalSong.setting(\.title, to: "Tide")
    let rig = rig(on: true, in: PreviewLibrary.practiced())
    return VStack(alignment: .leading, spacing: 12) {
        PlayerBar(
            player: .previewLoading(song), session: nil, rig: rig, startSession: {}, showPlay: {})
        PlayerBar(
            player: .failed(song, .tracksUnreadable), session: nil, rig: rig, startSession: {},
            showPlay: {})
    }
    .frame(width: 960)
    .environment(MetronomeModel(offline: true))
}

#Preview("The rig on, a song playing, at four widths") {
    barsOutsideASession(playing: .preview(playback: .playing(.take(.playing(0)))))
}

#Preview("The rig on, a long title playing, at four widths") {
    barsOutsideASession(
        playing: .preview(PreviewLibrary.longTitleSong, playback: .playing(.take(.playing(0)))))
}

#Preview("The rig on, a name of 20 characters playing, at four widths") {
    barsOutsideASession(
        playing: .preview(
            PreviewLibrary.typicalSong.setting(\.title, to: "Rain on the Tin Roof"),
            playback: .playing(.take(.playing(0)))))
}

#Preview("The rig on, a song moved in key, at the window a 1024-point screen opens") {
    let rig = rig(on: true, in: PreviewLibrary.practiced())
    return VStack(alignment: .leading, spacing: 12) {
        ForEach([KeyShift.none, .up(1), .down(12)], id: \.self) { shift in
            PlayerBar(
                player: moved(by: shift), session: nil, rig: rig, startSession: {}, showPlay: {}
            )
            .frame(width: 922)
        }
    }
    .environment(MetronomeModel(offline: true))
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

/// A song of unknown key playing, moved `shift` from its recording, its
/// name cut before the rig's controls. At 922 points the bar has a little
/// more room left than the key's forms differ by, so this shows the bar's
/// forms kept as the key moves, not a width where they'd change without
/// the key's room.
@MainActor
private func moved(by shift: KeyShift) -> PlayerModel {
    let player = PlayerModel.preview(
        PreviewLibrary.typicalSong.setting(\.title, to: "Over the Hill Again"),
        playback: .playing(.take(.playing(0))))
    player.keyShift = shift
    return player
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
