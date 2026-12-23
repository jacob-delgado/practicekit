import AppKit
import SwiftUI

/// Where a removed tab's file is kept, as the Trash wouldn't take it (a
/// drive without one): beside the song, renamed so Add Again won't bring
/// the tab back. Said plainly, not as a problem: the tab is removed, as
/// asked, and Undo still brings it back.
struct SetAsideTabNote: View {
    /// The file in the song's folder, renamed "Removed tab-<id>.gp".
    let file: URL

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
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

#Preview("Where the Trash wouldn't take the tab's file") {
    SetAsideTabNote(
        file: FileManager.default.temporaryDirectory.appending(
            path: "Removed tab-6F1C8E2A-3B4D-4E5F-9A0B-1C2D3E4F5A6B.musicxml")
    )
    .frame(width: 720, alignment: .leading)
    .padding()
}
