import AudioEngine
import Foundation
import Journal
import Library
import PracticeVocabulary
import Theory

/// Why a take couldn't be recorded, muted or deleted, said where the
/// takes are, with what Show in Finder selects.
struct TakeProblem: Equatable {
    /// What's said, with what to do.
    let said: String
    /// What Show in Finder selects: the folder that can't be changed, or
    /// the recording to move to the Trash there; none when there's
    /// nothing to do there.
    var shownInFinder: URL?
}

/// A take's Delete that asks first, as Finder does: one on a drive with
/// no Trash, deleted for good, and one whose recording is missing,
/// which leaves the list of takes in every library, as the practice
/// history is one for all of them.
struct TakeQuestion: Equatable {
    /// Why it asks.
    enum Reason: Equatable {
        /// The library's drive has no Trash: its recording is deleted
        /// immediately.
        case forGood
        /// Its recording isn't here: only the take goes.
        case recordingMissing
    }

    /// The take's identity.
    let take: UUID
    /// The take as its row names it: "“Take 3”", or "the take from Dec
    /// 14, 2026 at 9:41 AM".
    let named: String
    let reason: Reason

    /// The alert's title.
    var title: String {
        switch reason {
        case .forGood: "Are you sure you want to delete \(named)?"
        case .recordingMissing: "Delete \(named)?"
        }
    }

    /// What Delete does to a take whose recording is missing, as the
    /// practice history is one for every copy of the library.
    static let stopsListingIt =
        "PracticeKit stops listing it, here and in any other copy of your library. If its "
        + "recording turns up later, it stays where it is but isn't listed."

    /// What the alert says under its title.
    var message: String {
        switch reason {
        case .forGood:
            "\(named.prefix(1).uppercased() + named.dropFirst()) will be deleted immediately. "
                + "You can't undo this action."
        case .recordingMissing: Self.stopsListingIt
        }
    }
}

/// The takes kept beside the song: listed for the person practicing,
/// heard along with it or not, and deleted.
extension PlayerModel {
    /// Why Record does nothing while nobody practices, and what to do: a
    /// take is kept for the person who recorded it, and the window's
    /// notice says how to read the people again. It says, as
    /// ``takesKeptForTheirPlayer`` does in its place, that the person's
    /// takes are kept.
    static let nobodyPracticing =
        "Can't record until PracticeKit knows who's practicing: each take is kept for the "
        + "person who played it. The notice at the bottom of the window says how to fix that. "
        + "Your takes are safe, and show here again then."

    /// What the takes area says while nobody practices, as it lists none,
    /// until Record says why it can't: the person's are kept, not gone.
    static let takesKeptForTheirPlayer =
        "Any takes recorded along with this song are kept, and show here again once "
        + "PracticeKit knows who's practicing."

    /// Plays the person's take `id` along with the song, or not. Only
    /// the journal changes: a save that fails closes it, and its screen
    /// says so, so what's left to say is a change it refused.
    func setHeard(_ heard: Bool, take id: UUID) {
        guard let person else { return }
        do {
            try journal.setHeard(heard, ofTake: id, recordedBy: person)
            takeProblem = nil
        } catch {
            takeProblem = TakeProblem(said: "Couldn't change the take. Try again.")
        }
        loadTakes()
    }

    /// Deletes the person's take `id`, named `named`: its recording to
    /// the Trash, or, on a drive without one, asks first, as Finder
    /// does, then deletes it for good.
    func deleteTake(_ id: UUID, named: String) {
        Task {
            guard await AppTrash.isThere(for: song.folder) else {
                takeQuestion = TakeQuestion(take: id, named: named, reason: .forGood)
                return
            }
            trashTake(id, named: named)
        }
    }

    /// Asks before deleting the person's take `id`, named `named`, whose
    /// recording is missing: it leaves every library's list of takes.
    func deleteMissingTake(_ id: UUID, named: String) {
        takeQuestion = TakeQuestion(take: id, named: named, reason: .recordingMissing)
    }

    /// Deletes the take `question` asked about, Delete chosen: for good,
    /// or a missing one to the Trash where its recording turned up
    /// meanwhile, and for good on a drive without one.
    func delete(as question: TakeQuestion) {
        switch question.reason {
        case .forGood: deleteForGood(question.take)
        case .recordingMissing:
            Task {
                guard await AppTrash.isThere(for: song.folder) else {
                    return deleteForGood(question.take)
                }
                trashTake(question.take, named: question.named)
            }
        }
    }

    /// What Edit › Undo and Redo name a take's Delete.
    private static let deleteTakeName = "Delete Take"

    /// Moves the person's take `id`, named `named`, to the Trash, its
    /// recording, then its row (``TakeDeletion``), so a take whose
    /// recording can't be moved stays listed, said with why; one whose
    /// recording is missing goes all the same. Edit › Undo puts it back.
    /// A drive that turns out to have no Trash asks to delete it for
    /// good.
    private func trashTake(_ id: UUID, named: String) {
        guard let person else { return }
        let (folder, recorder) = (song.folder, person.id)
        do {
            guard let facts = try listed(id, recordedBy: person) else { return loadTakes() }
            let deleted = try TakeDeletion(recordedBy: person, in: journal).trash(
                facts,
                by: {
                    try TakeFiles.trash(id, recordedBy: recorder, in: folder, by: AppTrash.moveItem)
                },
                puttingBackBy: {
                    try TakeFiles.putBack($0, as: id, recordedBy: recorder, in: folder)
                })
            takeProblem = nil
            takesUndo.offer(Self.deleteTakeName) { [weak self] in
                self?.putBack(deleted, named: named)
            }
        } catch LibraryProblems.TakeFolderFailure.noTrash {
            takeQuestion = TakeQuestion(take: id, named: named, reason: .forGood)
        } catch let failure as LibraryProblems.TakeFolderFailure {
            takeProblem = notDeleted(id, recordedBy: recorder, because: failure)
        } catch {
            takeProblem = TakeProblem(said: "Couldn't delete the take. Try again.")
        }
        loadTakes()
    }

    /// Deletes the person's take `id` for good, on a drive with no Trash:
    /// its recording, then its row (``TakeDeletion``). No Undo: nothing
    /// is left to put back.
    private func deleteForGood(_ id: UUID) {
        guard let person else { return }
        let (folder, recorder) = (song.folder, person.id)
        do {
            guard let facts = try listed(id, recordedBy: person) else { return loadTakes() }
            try TakeDeletion(recordedBy: person, in: journal).delete(facts) {
                try TakeFiles.delete(id, recordedBy: recorder, in: folder)
            }
            takeProblem = nil
        } catch let failure as LibraryProblems.TakeFolderFailure {
            takeProblem = notDeleted(id, recordedBy: recorder, because: failure)
        } catch {
            takeProblem = TakeProblem(said: "Couldn't delete the take. Try again.")
        }
        loadTakes()
    }

    /// The person's take `id` of the song, as the journal lists it; nil
    /// for one gone meanwhile.
    private func listed(_ id: UUID, recordedBy person: Person) throws -> TakeFacts? {
        try journal.takes(of: song.id, recordedBy: person).first { $0.id == id }
    }

    /// Why the take `id`, `recorder`'s, couldn't be deleted, for its
    /// `failure`: what to do, or, for a cause no check names, Show in
    /// Finder on its recording, where Finder's own Move to Trash says
    /// what's in the way, never a free-space check that can't help.
    private func notDeleted(
        _ id: UUID, recordedBy recorder: UUID, because failure: LibraryProblems.TakeFolderFailure
    ) -> TakeProblem {
        guard failure == .other else {
            return TakeProblem(
                said: "Couldn't delete the take. "
                    + failure.whatToDo(song: song.name, then: "try again"),
                shownInFinder: failure.folderToShow)
        }
        return TakeProblem(
            said: Self.recordingNotDeleted,
            shownInFinder: TakeFiles.sound(of: id, recordedBy: recorder, in: song.folder))
    }

    /// What's said of a take whose recording couldn't be deleted, for a
    /// cause no check names: Finder's own Move to Trash says what's in
    /// the way.
    static let recordingNotDeleted =
        "Couldn't delete the take's recording. Click Show in Finder and move it to the Trash "
        + "there: Finder says what's in the way. Then delete the take here."

    /// Puts the take `deleted`, named `named`, back, as Edit › Undo of
    /// its Delete (``TakeDeletion``): its row, then its recording from
    /// the Trash, so a recording that can't come back leaves the take
    /// listed as missing, never a recording unlisted; one the Trash lost
    /// meanwhile isn't listed again. Redo deletes it again.
    private func putBack(_ deleted: DeletedTake, named: String) {
        guard let person else { return }
        let (folder, recorder, id) = (song.folder, person.id, deleted.facts.id)
        do {
            let undone = try TakeDeletion(recordedBy: person, in: journal).putBack(
                deleted, of: song.id
            ) { try TakeFiles.putBack($0, as: id, recordedBy: recorder, in: folder) }
            switch undone {
            case .putBack:
                takeProblem = nil
                takesUndo.offer(Self.deleteTakeName) { [weak self] in
                    self?.trashTake(id, named: named)
                }
            case .recordingDeleted:
                takeProblem = TakeProblem(
                    said: "Couldn't put the take back: its recording was deleted from the Trash.")
            }
        } catch let failure as LibraryProblems.TakeFolderFailure {
            takeProblem = TakeProblem(
                said: "Couldn't put the take's recording back from the Trash. "
                    + failure.whatToDo(song: song.name, then: "choose File › Put Back in Finder"),
                shownInFinder: failure.folderToShow)
        } catch {
            takeProblem = TakeProblem(
                said: "Couldn't put the take back. Its recording is in the Trash.")
        }
        loadTakes()
    }

    /// What Show in Finder selects for a take that can't be played: its
    /// recording, to try in another app, or, where that's missing, the
    /// song's folder.
    func inFinder(_ take: TakeFiles.Unplayable) -> URL {
        guard let person, take.reason == .unreadable else { return song.folder }
        return TakeFiles.sound(of: take.id, recordedBy: person.id, in: song.folder)
    }

    /// Reads the person's takes of the song, their rows from the journal,
    /// then their sounds off the main actor, and plays the heard ones
    /// along; takes already read keep their sound rather than read it
    /// again. A load asked for meanwhile lands instead of this one. With
    /// nobody practicing there are none. Notes whether anyone else among
    /// the people keeps takes of the song, to say theirs show only to
    /// them.
    func loadTakes() {
        guard let player, let person else { return }
        let (journal, song) = (journal, song)
        let readAgain: @MainActor () -> Void = { [weak self] in self?.loadTakes() }
        let read = problems.owned(by: practicing).read(
            .notRead("\(song.name)'s takes"), readAgain: readAgain
        ) {
            (
                rows: try journal.takes(of: song.id, recordedBy: person),
                othersRecorded: try journal.othersHaveTakes(of: song.id, besides: person)
            )
        }
        guard let read else { return }
        othersRecorded = read.othersRecorded
        takesLoad += 1
        let load = takesLoad
        let known = Dictionary(takes.map { ($0.take.id, $0.take) }) { first, _ in first }
        let (folder, rate, recorder) = (song.folder, player.sampleRate, person.id)
        Task { [self] in
            let loaded = await Task.detached(priority: .userInitiated) {
                TakeFiles.load(
                    read.rows, recordedBy: recorder, from: folder, sampleRate: rate,
                    reusing: known)
            }.value
            guard load == takesLoad, self.player === player else { return }
            takes = loaded.kept
            unplayableTakes = loaded.unplayable
            player.use(TakeList(loaded.kept.filter(\.isHeard).map(\.take)))
        }
    }

    /// "Take 2, from 0:12 at 75%, Key up 2 frets (B minor)": the speed
    /// and Key it plays along at, the key heard named as the Key control
    /// names it where the song's is known.
    func describe(_ kept: TakeFiles.Kept, number: Int) -> String {
        let from = WaveformView.clock(
            Double(kept.take.sourceStart) / max(1, player?.sampleRate ?? 1))
        let speed = Int((kept.take.speed * 100).rounded())
        let key = kept.take.pitch.keyShift
        return "Take \(number), from \(from)" + (speed == 100 ? "" : " at \(speed)%")
            + (key == .none ? "" : ", Key " + key.saidAsMoved(recorded: likelyKey))
    }

    /// What the song must play at for `kept` to play along, said, as the
    /// player holds it out at any other; nil while it plays along.
    func playsAlongOnly(_ kept: TakeFiles.Kept) -> String? {
        kept.take.needs(toPlayAlongWith: songPlaying)?.said(recordedIn: likelyKey)
    }
}
