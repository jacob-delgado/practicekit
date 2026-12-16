import Foundation
import Library
import Observation
import SwiftUI

/// Renaming a song from its row in the sidebar: its title changes, and its
/// folder, named for its ID, stays, so its practice and everything kept
/// beside it stay its own.
@MainActor
@Observable
final class SongRename {
    /// The song whose new title is being asked for.
    var asked: Song?
    /// Why the last rename didn't happen, to say so.
    var problem: String?

    /// Gives `song` the title `title`, then tells the windows the library
    /// changed, or says why it couldn't.
    func rename(_ song: Song, to title: String) {
        do {
            try SongInfo.saveTitle(title, inSongFolder: song.folder)
        } catch {
            problem =
                "\(song.name) couldn't be renamed. Check that you can open its folder in Finder, "
                + "then try again."
            return
        }
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
    }
}

/// Asks for a song's new title (``SongRename``), and says when it couldn't
/// be saved.
struct AsksForSongTitle: ViewModifier {
    @Bindable var rename: SongRename

    func body(content: Content) -> some View {
        content
            .sheet(item: $rename.asked) { song in
                NameSheet(title: "Rename Song", initial: song.name, prompt: "Title") {
                    rename.rename(song, to: $0)
                }
            }
            .alert("Couldn't Rename the Song", isPresented: hasProblem) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(rename.problem ?? "")
            }
    }

    private var hasProblem: Binding<Bool> {
        Binding {
            rename.problem != nil
        } set: {
            if !$0 { rename.problem = nil }
        }
    }
}
