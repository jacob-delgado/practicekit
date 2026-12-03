import SwiftUI

extension FocusedValues {
    /// The player of the window in front, for the Playback menu.
    @Entry var player: PlayerModel?
}

/// The Playback menu. Every playback action is here with its shortcut (HIG:
/// "The menu bar"); page-turner pedals send these same keys.
struct PlaybackCommands: Commands {
    @FocusedValue(\.player) private var player

    var body: some Commands {
        CommandMenu("Playback") {
            // Disabled with no song open, so Space reaches the metronome's
            // Start in its own window.
            Button(player?.isPlaying == true ? "Pause" : "Play") { player?.togglePlay() }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(player == nil)
            Divider()
            Button("Set Loop Start") { player?.setLoopStart() }
                .keyboardShortcut("[", modifiers: [])
            Button("Set Loop End") { player?.setLoopEnd() }
                .keyboardShortcut("]", modifiers: [])
            Button("Clear Loop") { player?.setLoop(nil) }
                .keyboardShortcut("\\", modifiers: [])
            Divider()
            Button("Slower") { player?.changeSpeed(by: -0.05) }
                .keyboardShortcut("-", modifiers: [])
            Button("Faster") { player?.changeSpeed(by: 0.05) }
                .keyboardShortcut("=", modifiers: [])
            Button("Key Down") { player.map { $0.keyShift = max($0.keyShift - 1, -12) } }
                .keyboardShortcut(.downArrow, modifiers: .option)
            Button("Key Up") { player.map { $0.keyShift = min($0.keyShift + 1, 12) } }
                .keyboardShortcut(.upArrow, modifiers: .option)
        }
    }
}
