import Foundation
import Journal
import Library
import Observation
import SwiftUI

/// Renaming a song from its row in the sidebar: its title, kept by the
/// journal, changes, and its folder, named for its ID, stays, so its
/// practice and everything kept beside it stay its own.
@MainActor
@Observable
final class SongRename {
    /// A rename the journal couldn't save, to say so and try again: each
    /// failure another, so the alert that showed one clears only it.
    struct Failed: Equatable, Identifiable {
        let id = UUID()
        let song: Song
        let title: String
        /// Whether trying again could help: not when the journal refused
        /// the title as invalid, as it would again.
        let canTryAgain: Bool
    }

    /// The song whose new title is being asked for.
    var asked: Song?
    /// The rename that couldn't be saved, until it is tried again or
    /// given up.
    var failed: Failed?
    @ObservationIgnored private let journal: Journal

    /// Renames songs as `journal` keeps them.
    init(journal: Journal) {
        self.journal = journal
    }

    /// Gives `song` the title `title`, then tells the windows the library
    /// changed, or keeps what failed, to say so and try again.
    func rename(_ song: Song, to title: String) {
        do {
            #if DEBUG
                try UITestJournal.refuseRenameIfAsked()
            #endif
            try journal.setTitle(title, ofSong: song.id)
        } catch {
            // Said, with Try Again unless refused: the title typed is kept
            // to save again.
            let isRefused = OpenLibrary.journalFailure(error) == .refusedAsInvalid
            failed = Failed(song: song, title: title, canTryAgain: !isRefused)
            return
        }
        failed = nil
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
    }

    /// What a rename that couldn't be saved says: both titles, and,
    /// where trying again can't help, that the song keeps its name.
    /// Where it can, the alert's Try Again is the next step, which the
    /// HIG asks the words not to explain.
    static func sentence(_ failed: Failed) -> String {
        let couldnt =
            "PracticeKit couldn't save “\(failed.title)” as the title of “\(failed.song.name)”"
        guard failed.canTryAgain else {
            return "\(couldnt), and trying again won't help. The song keeps its name."
        }
        return "\(couldnt)."
    }
}

/// Asks for a song's new title (``SongRename``), from its row's Rename…
/// or File › Rename Song…, and says when it couldn't be saved.
struct AsksForSongTitle: ViewModifier {
    @Bindable var rename: SongRename

    func body(content: Content) -> some View {
        content
            .sheet(item: $rename.asked) { song in
                Self.sheet(for: song) { rename.rename(song, to: $0) }
            }
            .focusedSceneValue(\.songRename, rename)
            .alert(Self.failureTitle, item: failure) { failed in
                if failed.canTryAgain {
                    Button(Self.tryAgain) {
                        // On the next turn, once the alert has closed, so a
                        // second failure opens one of its own; said sooner,
                        // it stays all the same (`failure`).
                        Task { rename.rename(failed.song, to: failed.title) }
                    }
                    .keyboardShortcut(.defaultAction)
                    Button(Self.cancel, role: .cancel) {}
                } else {
                    Button(Self.okay, role: .cancel) {}
                }
            } message: { failed in
                Text(SongRename.sentence(failed))
            }
    }

    /// What asks for `song`'s new title, saving it with `save`.
    static func sheet(for song: Song, save: @escaping (String) -> Void) -> NameSheet {
        NameSheet(title: "Rename Song", initial: song.name, prompt: "Title", save: save)
    }

    /// The title of what a rename that couldn't be saved says.
    static let failureTitle = "Couldn't Rename the Song"

    /// The buttons a rename that couldn't be saved offers, the default
    /// first: Try Again and Cancel, or OK alone where trying again can't
    /// help.
    static func answers(to failed: SongRename.Failed) -> [String] {
        failed.canTryAgain ? [tryAgain, cancel] : [okay]
    }

    private static let tryAgain = "Try Again"
    private static let cancel = "Cancel"
    private static let okay = "OK"

    /// The rename that failed, while said; dismissed, the alert clears
    /// the one it showed, and only it.
    private var failure: Binding<SongRename.Failed?> {
        let shown = rename.failed?.id
        return Binding {
            rename.failed
        } set: {
            if $0 == nil { rename.failed.dismiss(shown) }
        }
    }
}

#if DEBUG
    #Preview("Rename a song") {
        AsksForSongTitle.sheet(for: PreviewLibrary.typicalSong) { _ in }
    }

    #Preview("A rename that couldn't be saved") {
        let failed = SongRename.Failed(
            song: PreviewLibrary.typicalSong, title: "Harbor Road (Live)", canTryAgain: true)
        return AlertWords(
            title: AsksForSongTitle.failureTitle, message: SongRename.sentence(failed),
            buttons: AsksForSongTitle.answers(to: failed))
    }

    #Preview("A rename refused for good") {
        let failed = SongRename.Failed(
            song: PreviewLibrary.typicalSong, title: "Harbor Road (Live)", canTryAgain: false)
        return AlertWords(
            title: AsksForSongTitle.failureTitle, message: SongRename.sentence(failed),
            buttons: AsksForSongTitle.answers(to: failed))
    }
#endif
