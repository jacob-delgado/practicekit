import AppKit
import SwiftUI
import Tabs

/// What the tab panel says of the tab just removed: that Edit › Undo
/// brings it back, while it does, and where its file is kept where the
/// Trash wouldn't take it (a drive without one): beside the song, renamed
/// so Add Again won't bring the tab back. Said plainly, not as a problem:
/// the tab is removed, as asked.
struct RemovedTabNote: View {
    /// Where the removed tab's file went.
    let removal: SongTab.Removal
    let offersUndo: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if offersUndo {
                Text("Edit › Undo \(TabLane.removingName) (⌘Z) brings it back.")
            }
            if case .setAside(let file) = removal {
                Text(
                    "The Trash wouldn't take the tab's file, so it's kept in the song's folder as "
                        + "“\(file.lastPathComponent)”."
                )
                .fixedSize(horizontal: false, vertical: true)
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([file])
                }
            }
        }
    }
}

#Preview("Moved to the Trash, Undo offered") {
    RemovedTabNote(
        removal: .trashed(FileManager.default.temporaryDirectory.appending(path: "tab.gp")),
        offersUndo: true
    )
    .frame(width: 720, alignment: .leading)
    .padding()
}

#Preview("Kept beside the song, the Trash wouldn't take it") {
    RemovedTabNote(
        removal: .setAside(
            FileManager.default.temporaryDirectory.appending(
                path: "Removed tab-6F1C8E2A-3B4D-4E5F-9A0B-1C2D3E4F5A6B.musicxml")),
        offersUndo: true
    )
    .frame(width: 720, alignment: .leading)
    .padding()
}
