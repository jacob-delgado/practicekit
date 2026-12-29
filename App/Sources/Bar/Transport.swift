import AudioEngine
import Journal
import SwiftUI

/// Back to the loop's start, play or pause, stop, and the song's volume:
/// a slider, or where the bar has no room for one, a speaker button that
/// opens it, as a narrow Mac window collapses a slider, one click away.
struct Transport: View {
    let player: PlayerModel?
    /// Whether the song's volume shows with no song open, dimmed at the
    /// level the song plays at: in a session with a song, on a step that
    /// doesn't open it, so stepping never moves what is beside it.
    var keepsTheVolume = false
    /// The session's step, if one runs, whose change closes the volume's
    /// popover.
    var step: Int?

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
            if player != nil || keepsTheVolume {
                ViewThatFits(in: .horizontal) {
                    SongVolumeSlider(player: player)
                    SongVolumeButton(player: player, step: step)
                }
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .disabled(player?.phase.isReady != true)
    }
}

/// The song's volume, a speaker at each end saying what it sets, as the
/// system's volume slider does: beside the slider, not its value labels,
/// which macOS makes buttons with no name. With no song open, the level
/// the next song plays at.
private struct SongVolumeSlider: View {
    let player: PlayerModel?
    var width: CGFloat = 80
    @Environment(\.isEnabled) private var isEnabled
    /// The person practicing's, whose song volume the next song plays at;
    /// a preview without them, at full.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?

    var body: some View {
        HStack(spacing: 4) {
            speaker("speaker.fill")
            Slider(
                value: Binding(
                    get: { player?.songVolume ?? Float(preferences?.songVolume ?? 1) },
                    set: { player?.songVolume = $0 }),
                in: 0...1
            ) { Text("Song volume") }
            .labelsHidden()
            .frame(width: width)
            // Dimmed on the bar's material, the system's track all but
            // vanishes, leaving a lone knob: one drawn behind it keeps it
            // a slider.
            .background {
                if !isEnabled {
                    Capsule().fill(.quaternary).frame(height: 4).accessibilityHidden(true)
                }
            }
            speaker("speaker.wave.3.fill")
        }
        .help("The song's volume against your guitar")
    }

    /// A speaker at the slider's end, dimmed with it, as a symbol isn't.
    private func speaker(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .foregroundStyle(isEnabled ? .primary : .tertiary)
            .accessibilityHidden(true)
    }
}

/// The song's volume as a speaker whose waves say how loud it is, which
/// opens the slider; with no song open, how loud the next song plays.
private struct SongVolumeButton: View {
    let player: PlayerModel?
    let step: Int?
    @State private var isOpen = false
    /// The person practicing's, whose song volume the next song plays at;
    /// a preview without them, at full.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?

    var body: some View {
        // As wide whatever its waves, so nothing beside it moves as the
        // song gets louder or quieter: a borderless button is as wide as
        // its symbol, so the widest one, unseen, holds the room.
        ZStack(alignment: .leading) {
            speaker("speaker.wave.3.fill").hidden()
            speaker(symbol)
                .accessibilityValue(Text(percent, format: .percent))
                .help("The song's volume against your guitar")
                .popover(named: "Song volume", isPresented: $isOpen, arrowEdge: .top) {
                    if let player { SongVolumePopover(player: player) }
                }
        }
        // Closed as the song goes, never left open with nothing in it,
        // and as a session's step changes: the bar's player, a focused
        // value, lags the step while the popover holds the keys.
        .onChange(of: player == nil) { _, isGone in
            if isGone { isOpen = false }
        }
        .onChange(of: step) { isOpen = false }
    }

    private func speaker(_ symbol: String) -> some View {
        Button("Song Volume", systemImage: symbol) { isOpen.toggle() }
    }

    /// The level as a whole percent, as it's said.
    private var percent: Double {
        let volume = player.map { Double($0.songVolume) } ?? preferences?.songVolume ?? 1
        return (volume * 100).rounded() / 100
    }

    /// Silent, with a slash, wherever it's said as 0%; else one to three
    /// waves as the song is louder.
    private var symbol: String {
        if percent <= 0 { return "speaker.slash.fill" }
        if percent < 1 / 3 { return "speaker.wave.1.fill" }
        if percent < 2 / 3 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }
}

/// The slider the button opens, taking the arrow keys as it opens, as
/// Song Quieter and Song Louder do, 5% a press onto whole 5%s: a Mac's
/// slider takes keys only once focused, which only Keyboard navigation
/// does, and most people leave that off.
private struct SongVolumePopover: View {
    let player: PlayerModel
    @FocusState private var takesKeys: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SongVolumeSlider(player: player, width: 160)
            .padding(16)
            .focusable()
            // The popover is the slider alone: a ring round it says nothing.
            .focusEffectDisabled()
            .focused($takesKeys)
            .defaultFocus($takesKeys, true)
            .onKeyPress(keys: [.leftArrow, .downArrow]) { _ in turn(.quieter) }
            .onKeyPress(keys: [.rightArrow, .upArrow]) { _ in turn(.louder) }
            .onKeyPress(.escape) {
                dismiss()
                return .handled
            }
    }

    private func turn(_ nudge: VolumeNudge) -> KeyPress.Result {
        player.nudgeSongVolume(nudge)
        return .handled
    }
}

#Preview("A song open") {
    Transport(player: .preview())
        .padding()
}

#Preview("No song open") {
    Transport(player: nil)
        .padding()
}

#Preview("A session's step that doesn't open its song") {
    Transport(player: nil, keepsTheVolume: true)
        .padding()
}

#Preview("The slider the volume button opens") {
    SongVolumePopover(player: .preview())
}

#Preview("The volume as a button, where the bar is narrow") {
    Transport(player: .preview())
        .frame(width: 140)
        .padding()
}
