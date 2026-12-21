import AppKit
import SwiftUI

/// The song's tab and lyrics in the File menu: importing and removing
/// them, which the panels offer too (HIG: every command has a menu item).
struct GuideCommands: Commands {
    @FocusedValue(\.player) private var player

    /// The player in front, none while a sheet is (``SheetInFront``).
    private var playerWithoutASheet: PlayerModel? {
        SheetInFront.shared.isShowing ? nil : player
    }

    /// The player in front with its song ready: the panels an import
    /// opens are shown only then.
    private var readyPlayer: PlayerModel? {
        playerWithoutASheet?.phase.isReady == true ? playerWithoutASheet : nil
    }

    var body: some Commands {
        CommandGroup(after: .importExport) {
            Button("Import Tab…") {
                player?.tabLane.isShown = true
                player?.tabLane.isChoosingFile = true
            }
            .disabled(readyPlayer == nil)
            Button("Import Lyrics File…") {
                player?.showsLyrics = true
                player?.isChoosingLyricsFile = true
            }
            .disabled(readyPlayer == nil)
            Button("Remove Tab") { player?.tabLane.remove() }
                .disabled(playerWithoutASheet?.tabLane.adopted == nil)
            Button("Remove Lyrics") { player?.lyricsLane.remove() }
                .disabled(playerWithoutASheet?.lyricsLane.lyrics == nil)
        }
    }
}
