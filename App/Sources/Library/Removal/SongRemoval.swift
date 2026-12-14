import AudioEngine
import Foundation
import Library
import Observation
import SwiftUI

/// Moving a song to the Trash, from Settings › Library, the song's row in
/// the sidebar or File › Move to Trash, all asking alike: everything that
/// goes with it, what it frees, and how to bring it back. Before its folder
/// goes, every window showing the song closes it, keeping a take being
/// recorded, so nothing is written where it was.
@MainActor
@Observable
final class SongRemoval {
    /// A song asked about, its folder measured.
    struct Asked: Identifiable {
        let song: Song
        /// What everything in its folder takes: what emptying the Trash frees.
        let bytes: Int64
        /// The takes recorded along with it, kept in its folder.
        let takes: Int
        var id: Song.ID { song.id }
    }

    /// The song waiting for the person to confirm.
    var asked: Asked?
    /// Why the last song confirmed wasn't moved, to say so.
    var problem: String?
    @ObservationIgnored private let location: LibraryLocation
    @ObservationIgnored private let removed: (Song) -> Void
    @ObservationIgnored private var measuring: Task<Void, Never>?

    /// Removal from the library at `location`, telling `removed` of each
    /// song moved to the Trash.
    init(location: LibraryLocation, removed: @escaping (Song) -> Void = { _ in }) {
        self.location = location
        self.removed = removed
    }

    /// Asks about moving `song` to the Trash, once its folder is measured.
    func ask(about song: Song) {
        measuring?.cancel()
        measuring = Task {
            let asked = await Self.measure(song)
            guard !Task.isCancelled else { return }
            self.asked = asked
        }
    }

    /// `song` with what its folder takes and its takes, read away from the
    /// main actor: every file of its folder is measured.
    @concurrent
    private nonisolated static func measure(_ song: Song) async -> Asked {
        Asked(
            song: song, bytes: FolderSize.bytes(in: song.folder),
            takes: TakeFiles.list(in: song.folder).count)
    }

    /// The Trash a song goes to: the Mac's, or under UI test one in the
    /// test's library, so a run never fills the Mac's.
    private static var trash: (URL) throws -> Void {
        #if DEBUG
            if UITestLibrary.isActive { return UITestLibrary.trash }
        #endif
        return { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    }

    /// Moves `asked`'s song to the Trash, every window showing it closing
    /// it first, then tells the windows the library changed.
    func confirm(_ asked: Asked) {
        let song = asked.song
        problem = nil
        NotificationCenter.default.post(name: .songWillBeRemoved, object: song.id)
        do {
            try SongStorage.moveToTrash(song, in: location, trash: Self.trash)
        } catch SongStorage.RemovalFailure.isTheLibrary {
            problem =
                "\(song.name) is your library folder itself, so it can't be moved to the Trash. "
                + "Move its files into a folder of their own in Finder, then try again."
            return
        } catch {
            problem =
                "\(song.name) couldn't be moved to the Trash. Check that you can open its folder "
                + "in Finder, then try again."
            return
        }
        removed(song)
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
    }

    /// "Move “Harbor Road” to the Trash?"
    static func question(_ asked: Asked) -> String {
        "Move “\(asked.song.name)” to the Trash?"
    }

    /// Everything that goes, what emptying the Trash frees, what stays, and
    /// how to bring it back: its folder dragged back where it was, which
    /// brings its practice back with it. Not Finder's Put Back, which an
    /// app's move to the Trash doesn't reliably offer.
    static func consequence(_ asked: Asked) -> String {
        let takes =
            switch asked.takes {
            case 0: ""
            case 1: ", and your recorded take"
            default: ", and your \(asked.takes) recorded takes"
            }
        let frees = asked.bytes.formatted(.fileSize)
        let home = asked.song.folder.deletingLastPathComponent().lastPathComponent
        return "Everything in its folder goes with it: its separated tracks, mixes, sections, "
            + "chords, lyrics and tab\(takes). Emptying the Trash frees \(frees). Your practice "
            + "with it stays in your journal. To bring the song back, drag its folder from the "
            + "Trash back into the “\(home)” folder."
    }
}

extension Notification.Name {
    /// A song is about to be moved to the Trash (its id is the object):
    /// a window showing it closes it first.
    static let songWillBeRemoved = Notification.Name("PracticeKitSongWillBeRemoved")
}

/// Asks before moving a song to the Trash, as `removal` asks, and says why
/// one couldn't be moved.
struct ConfirmsSongRemoval: ViewModifier {
    @Bindable var removal: SongRemoval

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                removal.asked.map(SongRemoval.question) ?? "", isPresented: isAsking,
                presenting: removal.asked
            ) { asked in
                Button("Move to Trash", role: .destructive) { removal.confirm(asked) }
                Button("Cancel", role: .cancel) {}
            } message: { asked in
                Text(SongRemoval.consequence(asked))
            }
            .alert("Couldn't Move to the Trash", isPresented: hasProblem) {
                Button("OK") {}
            } message: {
                Text(removal.problem ?? "")
            }
    }

    private var isAsking: Binding<Bool> {
        Binding {
            removal.asked != nil
        } set: {
            if !$0 { removal.asked = nil }
        }
    }

    private var hasProblem: Binding<Bool> {
        Binding {
            removal.problem != nil
        } set: {
            if !$0 { removal.problem = nil }
        }
    }
}

/// The dialog's words in a plain view: a dialog presented in a preview
/// crashes the preview's host. Harbor Road with `takes` recorded.
@MainActor
private func removalWords(takes: Int) -> some View {
    let asked = SongRemoval.Asked(
        song: PreviewLibrary.typicalSong, bytes: 231_000_000, takes: takes)
    return VStack(spacing: 8) {
        Text(SongRemoval.question(asked)).font(.headline)
        Text(SongRemoval.consequence(asked))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
    .frame(width: 260)
    .padding(20)
}

#Preview("Move to the Trash, with 7 recorded takes") {
    removalWords(takes: 7)
}

#Preview("Move to the Trash, with no takes") {
    removalWords(takes: 0)
}
