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
    /// Who the takes that go are whose: the person practicing, nil while
    /// nobody is, and everyone among the people.
    struct People {
        let practicing: UUID?
        let everyone: Set<UUID>
    }

    /// A song asked about, its folder measured.
    struct Asked: Identifiable {
        let song: Song
        /// What everything in its folder takes: what emptying the Trash frees.
        let bytes: Int64
        /// The takes recorded along with it, by whom: every one goes, as
        /// they are kept in its folder.
        let takes: TakeFiles.Count
        /// Whether anyone else practices here, whose practice with it
        /// stays in their journal too.
        let isShared: Bool
        var id: Song.ID { song.id }
    }

    /// The song waiting for the person to confirm.
    var asked: Asked?
    /// Why the last song confirmed wasn't moved, to say so.
    var problem: String?
    @ObservationIgnored private let location: LibraryLocation
    /// Who's practicing now, and everyone among the people: whose the
    /// takes are.
    @ObservationIgnored private let people: () -> People
    @ObservationIgnored private let removed: (Song) -> Void
    @ObservationIgnored private var measuring: Task<Void, Never>?

    /// Removal from the library at `location`, telling `removed` of each
    /// song moved to the Trash, and saying whose the takes that go are, as
    /// `people` names who's practicing and everyone else.
    init(
        location: LibraryLocation, people: @escaping () -> People,
        removed: @escaping (Song) -> Void = { _ in }
    ) {
        self.location = location
        self.people = people
        self.removed = removed
    }

    /// Asks about moving `song` to the Trash, once its folder is measured.
    func ask(about song: Song) {
        measuring?.cancel()
        let people = people()
        measuring = Task {
            let asked = await Self.measure(song, people: people)
            guard !Task.isCancelled else { return }
            self.asked = asked
        }
    }

    /// `song` with what its folder takes and its takes, by whom of
    /// `people`, read away from the main actor: every file of its folder
    /// is measured, and its takes read once.
    @concurrent
    private nonisolated static func measure(_ song: Song, people: People) async -> Asked {
        Asked(
            song: song, bytes: FolderSize.bytes(in: song.folder),
            takes: TakeFiles.count(
                in: song.folder, practicing: people.practicing, among: people.everyone),
            isShared: people.everyone.count > 1)
    }

    /// Moves `asked`'s song to the Trash, every window showing it closing
    /// it first, then tells the windows the library changed.
    func confirm(_ asked: Asked) {
        let song = asked.song
        problem = nil
        NotificationCenter.default.post(name: .songWillBeRemoved, object: song.id)
        do {
            try SongStorage.moveToTrash(song, in: location, trash: AppTrash.move)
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
        let takes = takesGoing(asked.takes)
        let frees = asked.bytes.formatted(.fileSize)
        let home = asked.song.folder.deletingLastPathComponent().lastPathComponent
        let practice =
            asked.isShared
            ? "Everyone's practice with it stays in their journal."
            : "Your practice with it stays in your journal."
        return "Everything in its folder goes with it: its separated tracks, mixes, sections, "
            + "chords, lyrics and tab\(takes). Emptying the Trash frees \(frees). \(practice) "
            + "To bring the song back, drag its folder from the Trash back into the "
            + "“\(home)” folder."
    }

    /// The takes that go with the song, at the end of the list of what
    /// goes: the person's own, and those of the other people who practice
    /// here, who may not know theirs go too, never named; with nobody
    /// practicing, nobody's in particular.
    private static func takesGoing(_ takes: TakeFiles.Count) -> String {
        let all = takes.all
        let byOthers =
            takes.otherPeople == 1
            ? "someone else who practices here" : "other people who practice here"
        switch all {
        case 0: return ""
        case takes.yours:
            return all == 1 ? ", and your recorded take" : ", and your \(all) recorded takes"
        case takes.others:
            return all == 1
                ? ", and a take recorded by \(byOthers)"
                : ", and \(all) takes recorded by \(byOthers)"
        case 1: return ", and a recorded take"
        default:
            guard takes.others > 0 else { return ", and \(all) recorded takes" }
            let others = takes.others == 1 ? "one" : "\(takes.others)"
            return ", and \(all) recorded takes, \(others) of them by \(byOthers)"
        }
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
/// crashes the preview's host. Harbor Road with `takes` recorded, on a
/// Mac `isShared` with others.
@MainActor
private func removalWords(
    all: Int, yours: Int = 0, others: Int = 0, otherPeople: Int = 0, isShared: Bool = true
) -> some View {
    let asked = SongRemoval.Asked(
        song: PreviewLibrary.typicalSong, bytes: 231_000_000,
        takes: TakeFiles.Count(all: all, yours: yours, others: others, otherPeople: otherPeople),
        isShared: isShared)
    return VStack(spacing: 8) {
        Text(SongRemoval.question(asked)).font(.headline)
        Text(SongRemoval.consequence(asked))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
    .frame(width: 260)
    .padding(20)
}

#Preview("Move to the Trash, with 7 recorded takes, practicing alone") {
    removalWords(all: 7, yours: 7, isShared: false)
}

#Preview("Move to the Trash, with takes of someone else's") {
    removalWords(all: 10, yours: 7, others: 3, otherPeople: 1)
}

#Preview("Move to the Trash, with takes of two other people's") {
    removalWords(all: 10, yours: 7, others: 3, otherPeople: 2)
}

#Preview("Move to the Trash, with only someone else's takes") {
    removalWords(all: 3, others: 3, otherPeople: 1)
}

#Preview("Move to the Trash, with nobody practicing") {
    // Nobody practices only while the people aren't read: none are shared.
    removalWords(all: 4, isShared: false)
}

#Preview("Move to the Trash, with no takes") {
    removalWords(all: 0, isShared: false)
}
