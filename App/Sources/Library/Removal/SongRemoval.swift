import AudioEngine
import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary
import SwiftUI

/// Where a song moved to the Trash, or put back, is noted: the journal,
/// and the host, which says what a note that closed the journal left once
/// the journal screen shows, as the window that would have said it closes
/// with the journal.
struct SongTrash {
    let noteTrashed: @MainActor (SongID, URL) throws -> Void
    let notePutBack: @MainActor (SongID) throws -> Void
    let sayAfterClose: @MainActor (String) -> Void

    /// Notes in `journal`, the host saying what a note that closed it
    /// left.
    init(journal: Journal, host: JournalHost) {
        noteTrashed = { song, folder in
            #if DEBUG
                try UITestJournal.refuseTrashNoteIfAsked()
            #endif
            try journal.moveToTrash(song, to: folder)
        }
        notePutBack = { try journal.putBack($0) }
        sayAfterClose = { host.sayAfterClose($0) }
    }

    private init() {
        noteTrashed = { _, _ in }
        notePutBack = { _ in }
        sayAfterClose = { _ in }
    }

    /// Notes nothing, for a preview.
    static let preview = SongTrash()
}

/// Moving a song to the Trash, from Settings › Library, the song's row in
/// the sidebar or Song › Move to Trash…, all asking alike: what goes with
/// it, what emptying the Trash frees, and that it can be put back; and
/// putting it back. Each is offered to Edit › Undo and Redo in the window
/// (``TrashUndo``). Before its folder goes, every window showing the song
/// closes it, keeping a take being recorded, so nothing is written where
/// it was. Each move and its note in the journal are one main-actor turn,
/// so a scan begun before leaves the song as the note says.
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
        let takes: TakeCount
        /// Whether anyone else practices here, whose practice with it
        /// stays in their journal too.
        let isShared: Bool
        var id: Song.ID { song.id }
    }

    /// The song waiting for the person to confirm.
    var asked: Asked?
    /// Why the last song confirmed, or put back, wasn't moved, to say so,
    /// and what the person can do about it: each one said another, its
    /// words alike or not, so the alert that showed one clears only it.
    struct Problem: Equatable, Identifiable {
        let id = UUID()
        let title: String
        let sentence: String
        /// What Try Again does; nil where trying again can't help.
        var tryAgain: Attempt?
        /// The folder Show in Finder shows, as the sentence says to look
        /// at it; nil where it says nothing of one.
        var folder: URL?
    }

    /// What Try Again does about a song that wasn't moved.
    enum Attempt: Equatable {
        /// Asks about moving the song to the Trash again.
        case ask(Song)
        /// Moves the song, by its name, to the Trash again, unasked, as
        /// Edit › Undo Put Back did.
        case move(SongID, named: String)
        /// Puts the song back from the Trash again.
        case putBack(TrashedSong)
    }

    /// Why the last song confirmed, or put back, wasn't moved.
    var problem: Problem?
    @ObservationIgnored private let location: LibraryLocation
    @ObservationIgnored private let trash: SongTrash
    /// Who's practicing now, and everyone among the people: whose the
    /// takes are.
    @ObservationIgnored private let people: () -> People
    @ObservationIgnored private let removed: (SongID) -> Void
    @ObservationIgnored private var measuring: Task<Void, Never>?
    /// Edit › Undo and Redo of the moves and puts back made here, on the
    /// window's undo manager, which its view hands it.
    @ObservationIgnored let undo = TrashUndo()

    /// Removal from the library at `location`, noted by `trash`, telling
    /// `removed` of each song moved to the Trash, and saying whose the
    /// takes that go are, as `people` names who's practicing and everyone
    /// else.
    init(
        location: LibraryLocation, trash: SongTrash, people: @escaping () -> People,
        removed: @escaping (SongID) -> Void = { _ in }
    ) {
        self.location = location
        self.trash = trash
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

    /// Moves `asked`'s song to the Trash, as ``move(_:named:askingAgain:)``
    /// does, Try Again asking again when it fails.
    func confirm(_ asked: Asked) {
        move(asked.song.id, named: asked.song.name, askingAgain: asked.song)
    }

    /// Moves song `id`, named `name`, to the Trash, every window showing it
    /// closing it first, notes it, then tells the windows the library
    /// changed; Edit › Undo puts it back. A folder that can't be moved is
    /// said with Try Again, asking about `askingAgain` when there is one
    /// and moving it unasked when not, and Show in Finder. A note that
    /// fails moves the folder back where it was, and says so: here, with
    /// Try Again unless the journal refused the note as invalid, as it
    /// would again, or on the journal screen when the failed save closed
    /// the journal and this window with it.
    private func move(_ id: SongID, named name: String, askingAgain: Song?) {
        problem = nil
        NotificationCenter.default.post(name: .songWillBeRemoved, object: id)
        let folder = SongFolder.folder(of: id, in: location)
        let again = askingAgain.map(Attempt.ask) ?? .move(id, named: name)
        let trashed: URL
        do {
            trashed = try SongStorage.moveToTrash(id, in: location, trash: AppTrash.moveItem)
        } catch {
            problem = Problem(
                title: Self.notMovedTitle, sentence: Self.notMoved(name), tryAgain: again,
                folder: folder)
            return
        }
        do {
            try trash.noteTrashed(id, trashed)
        } catch Journal.Failure.closed {
            let refused = Self.moveBack(trashed, to: folder, of: name, tryAgain: again)
            trash.sayAfterClose(refused.sentence)
            return
        } catch {
            // The journal carries on. The song may have changed since its
            // list was read, as when its folder was dragged back from the
            // Trash, so the windows read the library again.
            let isRefused = OpenLibrary.journalFailure(error) == .refusedAsInvalid
            problem = Self.moveBack(
                trashed, to: folder, of: name, tryAgain: isRefused ? nil : again)
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
            return
        }
        removed(id)
        let inTrash = TrashedSong(id: id, title: name, since: .now, folder: trashed)
        undo.moved(id) { [weak self] in self?.putBack(inTrash) }
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
    }

    /// Moves `trashed` back to `folder`, after the journal couldn't note
    /// the song `name` in the Trash, saying what happened and what to do:
    /// `tryAgain`, once the folder is back; nil when the journal refused
    /// the note as invalid, which trying again won't change.
    private static func moveBack(
        _ trashed: URL, to folder: URL, of name: String, tryAgain: Attempt?
    ) -> Problem {
        do {
            try FileManager.default.moveItem(at: trashed, to: folder)
            return Problem(
                title: notMovedTitle, sentence: movedBack(name, canTryAgain: tryAgain != nil),
                tryAgain: tryAgain)
        } catch {
            return Problem(
                title: notMovedTitle,
                sentence: leftInTrash(name, named: trashed.lastPathComponent), folder: trashed)
        }
    }

    /// The title of every alert a song not moved to the Trash shows.
    static let notMovedTitle = "Couldn't Move to the Trash"

    /// A folder that couldn't be moved to the Trash, `name` its song's.
    static func notMoved(_ name: String) -> String {
        "“\(name)” couldn't be moved to the Trash. Check that you can open its folder in "
            + "Finder, then try again."
    }

    /// A song `name` moved back as its note failed: whether trying again
    /// can help, as `canTryAgain` says.
    static func movedBack(_ name: String, canTryAgain: Bool) -> String {
        canTryAgain
            ? "PracticeKit couldn't move “\(name)” to the Trash, so it's still in your library."
            : "PracticeKit couldn't move “\(name)” to the Trash, and trying again won't help. "
                + "It's still in your library."
    }

    /// A song `name` whose folder couldn't come back from the Trash,
    /// where it is `named`.
    static func leftInTrash(_ name: String, named: String) -> String {
        "PracticeKit couldn't move “\(name)” to the Trash, and couldn't bring its folder back: "
            + "it's in the Trash, named “\(named)”. Drag it into the Songs folder in your "
            + "library to bring the song back."
    }

    /// Puts `song` back from the Trash into the library, notes it, then
    /// tells the windows the library changed; Edit › Undo moves it to the
    /// Trash again, unasked. Returns whether its folder is back; says why
    /// when it isn't. A note that fails leaves the folder back: the scan
    /// as the library is read again finds the song ready, and says so if
    /// it can't note that either.
    @discardableResult
    func putBack(_ song: TrashedSong) -> Bool {
        problem = nil
        do {
            try SongStorage.putBack(song.id, from: song.folder, in: location)
        } catch {
            problem = Self.problem(error, puttingBack: song)
            // The windows read the library again, so a row in the Trash
            // for a folder gone from it, or back already, goes as the
            // alert closes, rather than offer Put Back again.
            if error.outdatesTheList {
                NotificationCenter.default.post(name: .libraryChanged, object: nil)
            }
            return false
        }
        do {
            try trash.notePutBack(song.id)
        } catch Journal.Failure.closed {
            // This window closed with the journal; the scan as it opens
            // again finds the song ready. What any window offered of the
            // song would look for its folder in the Trash.
            undo.ended(song.id)
            return true
        } catch {
            // The journal carries on: the scan as the windows read the
            // library again finds the folder back, and notes the song
            // ready. No Undo is offered of a put back not noted.
            undo.ended(song.id)
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
            return true
        }
        undo.putBack(song.id) { [weak self] in
            self?.move(song.id, named: song.title, askingAgain: nil)
        }
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
        return true
    }

    /// Puts the song `id` back, asked from no window (a take's alert),
    /// where `trashed`, a window's list of the Trash, has it and its
    /// folder is in the Trash still: every window hears the ask, and the
    /// first puts it back, its folder gone from the Trash leaving the
    /// rest nothing to do.
    func putBack(asked id: SongID, among trashed: [TrashedSong]) {
        guard let song = trashed.first(where: { $0.id == id }),
            FileManager.default.fileExists(atPath: song.folder.path(percentEncoded: false))
        else { return }
        putBack(song)
    }

    /// Does again what failed, as `attempt` says.
    func tryAgain(_ attempt: Attempt) {
        switch attempt {
        case .ask(let song): ask(about: song)
        case .move(let id, let name): move(id, named: name, askingAgain: nil)
        case .putBack(let song): putBack(song)
        }
    }

    /// Why `song` couldn't be put back, with Try Again where trying again
    /// can help, and Show in Finder where the sentence says to look at
    /// its folder in the Trash.
    private static func problem(
        _ failure: PutBackFailure, puttingBack song: TrashedSong
    ) -> Problem {
        var problem = Problem(title: notPutBackTitle, sentence: sentence(failure, song.title))
        switch failure {
        case .inLibraryAlready, .goneFromTrash: break
        case .driveNotConnected: problem.tryAgain = .putBack(song)
        case .couldNotMove:
            problem.tryAgain = .putBack(song)
            problem.folder = song.folder
        }
        return problem
    }

    /// The title of the alert a song not put back shows.
    static let notPutBackTitle = "Couldn't Put Back"

    /// Why `title` couldn't be put back, and what to do.
    static func sentence(_ failure: PutBackFailure, _ title: String) -> String {
        switch failure {
        case .inLibraryAlready: "“\(title)” is in your library already."
        case .goneFromTrash:
            "“\(title)” is no longer in the Trash, so it can't be put back. Its practice "
                + "history stays."
        case .driveNotConnected(let drive): "Connect the drive “\(drive)” to put “\(title)” back."
        case .couldNotMove:
            "PracticeKit couldn't move “\(title)” back into your library. Check that you can open "
                + "the Trash in Finder, then try again."
        }
    }

    /// The button that moves the song.
    static let moveAnswer = "Move to Trash"

    /// "Move “Harbor Road” to the Trash?"
    static func question(_ asked: Asked) -> String {
        "Move “\(asked.song.name)” to the Trash?"
    }

    /// What goes to the Trash; that it can be put back, from the sidebar
    /// or by Edit › Undo; and what emptying the Trash frees, that it
    /// removes the song for good, and that its practice history stays:
    /// three sentences, as an alert's message is short.
    static func consequence(_ asked: Asked) -> String {
        let goes =
            switch takesGoing(asked.takes) {
            case nil: "Its tracks and mixes go to the Trash."
            case let takes?: "Its tracks, mixes and \(takes) go to the Trash."
            }
        let frees = asked.bytes.formatted(.fileSize)
        let whose = asked.isShared ? "everyone's" : "your"
        // Edit › Undo kept on one line, as the menu names it.
        return
            "\(goes) Put it back from the Trash at the end of the main window's sidebar, or with "
            + "Edit\u{00A0}›\u{00A0}Undo. Emptying the Trash frees \(frees) and removes it for "
            + "good; \(whose) practice history stays."
    }

    /// The takes that go with the song, last of what goes, nil for none:
    /// the person's own, and those of the other people who practice here,
    /// who may not know theirs go too, never named; with nobody
    /// practicing, nobody's in particular.
    private static func takesGoing(_ takes: TakeCount) -> String? {
        let all = takes.all
        let byOthers =
            takes.otherPeople == 1
            ? "someone else who practices here" : "other people who practice here"
        switch all {
        case 0: return nil
        case takes.yours:
            return all == 1 ? "your recorded take" : "your \(all) recorded takes"
        case takes.others:
            return all == 1
                ? "a take recorded by \(byOthers)" : "\(all) takes recorded by \(byOthers)"
        case 1: return "a recorded take"
        default:
            guard takes.others > 0 else { return "\(all) recorded takes" }
            let others = takes.others == 1 ? "one" : "\(takes.others)"
            return "\(all) recorded takes, \(others) of them by \(byOthers),"
        }
    }
}

extension Notification.Name {
    /// A song is about to be moved to the Trash (its id is the object):
    /// a window showing it closes it first.
    static let songWillBeRemoved = Notification.Name("PracticeKitSongWillBeRemoved")
    /// A song in the Trash is asked back from no window (its id is the
    /// object), as a take's alert asks: a window that lists it puts it
    /// back (``SongRemoval/putBack(asked:among:)``).
    static let songAskedBack = Notification.Name("PracticeKitSongAskedBack")
}

/// Asks before moving a song to the Trash, as `removal` asks, and says why
/// one couldn't be moved.
struct ConfirmsSongRemoval: ViewModifier {
    @Bindable var removal: SongRemoval
    @Environment(\.undoManager) private var undoManager

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                removal.asked.map(SongRemoval.question) ?? "", isPresented: isAsking,
                presenting: removal.asked
            ) { asked in
                Button(SongRemoval.moveAnswer, role: .destructive) {
                    removal.confirm(asked)
                }
                Button("Cancel", role: .cancel) {}
            } message: { asked in
                Text(SongRemoval.consequence(asked))
            }
            .alert(
                removal.problem?.title ?? "", isPresented: hasProblem, presenting: removal.problem
            ) { problem in
                if let again = problem.tryAgain {
                    Button("Try Again") {
                        // On the next turn, once the alert has closed, so a
                        // second failure opens one of its own; said sooner,
                        // it stays all the same (`hasProblem`).
                        Task { removal.tryAgain(again) }
                    }
                }
                if let folder = problem.folder {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([folder])
                    }
                }
                Button("OK", role: .cancel) {}
            } message: { problem in
                Text(problem.sentence)
            }
            .onChange(of: undoManager, initial: true) { _, undoManager in
                removal.undo.undoManager = undoManager
            }
            // The commands Undo and Redo would call go with the view.
            .onDisappear { removal.undo.endAll() }
    }

    private var isAsking: Binding<Bool> {
        Binding {
            removal.asked != nil
        } set: {
            if !$0 { removal.asked = nil }
        }
    }

    /// Whether a problem is said; dismissed, the alert clears the one it
    /// showed, and only it.
    private var hasProblem: Binding<Bool> {
        let shown = removal.problem?.id
        return Binding {
            removal.problem != nil
        } set: {
            if !$0 { removal.problem.dismiss(shown) }
        }
    }
}

#if DEBUG
    /// The dialog's words (``AlertWords``): Harbor Road with `takes`
    /// recorded, on a Mac `isShared` with others.
    @MainActor
    private func removalWords(
        all: Int, yours: Int = 0, others: Int = 0, otherPeople: Int = 0, isShared: Bool = true
    ) -> some View {
        let asked = SongRemoval.Asked(
            song: PreviewLibrary.typicalSong, bytes: 231_000_000,
            takes: TakeCount(all: all, yours: yours, others: others, otherPeople: otherPeople),
            isShared: isShared)
        return AlertWords(
            title: SongRemoval.question(asked), message: SongRemoval.consequence(asked),
            buttons: [SongRemoval.moveAnswer, "Cancel"], destructive: SongRemoval.moveAnswer,
            hasDefault: false)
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

    #Preview("Couldn't move to the Trash") {
        AlertWords(
            title: SongRemoval.notMovedTitle, message: SongRemoval.notMoved("Harbor Road"),
            buttons: ["Try Again", "Show in Finder", "OK"])
    }

    #Preview("Couldn't note the move, the folder back") {
        AlertWords(
            title: SongRemoval.notMovedTitle,
            message: SongRemoval.movedBack("Harbor Road", canTryAgain: true),
            buttons: ["Try Again", "OK"])
    }

    #Preview("Couldn't note the move, the folder back, trying again no help") {
        AlertWords(
            title: SongRemoval.notMovedTitle,
            message: SongRemoval.movedBack("Harbor Road", canTryAgain: false), buttons: ["OK"])
    }

    #Preview("Couldn't note the move, nor bring the folder back") {
        AlertWords(
            title: SongRemoval.notMovedTitle,
            message: SongRemoval.leftInTrash("Harbor Road", named: "Harbor Road 2"),
            buttons: ["Show in Finder", "OK"])
    }

    #Preview("Couldn't put back, its drive not connected") {
        AlertWords(
            title: SongRemoval.notPutBackTitle,
            message: SongRemoval.sentence(.driveNotConnected("Music Drive"), "Harbor Road"),
            buttons: ["Try Again", "OK"])
    }

    #Preview("Couldn't put back, in the library already") {
        AlertWords(
            title: SongRemoval.notPutBackTitle,
            message: SongRemoval.sentence(.inLibraryAlready, "Harbor Road"), buttons: ["OK"])
    }

    #Preview("Couldn't put back, gone from the Trash") {
        AlertWords(
            title: SongRemoval.notPutBackTitle,
            message: SongRemoval.sentence(.goneFromTrash, "Harbor Road"), buttons: ["OK"])
    }

    #Preview("Couldn't put back, its folder not moved") {
        AlertWords(
            title: SongRemoval.notPutBackTitle,
            message: SongRemoval.sentence(.couldNotMove, "Harbor Road"),
            buttons: ["Try Again", "Show in Finder", "OK"])
    }
#endif
