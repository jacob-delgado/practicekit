import AudioEngine
import Foundation
import Journal
import Library
import PracticeVocabulary
import Theory

/// Why a take couldn't be recorded, muted or deleted, said where the
/// takes are, with the folder that can't be changed, for Show in Finder.
struct TakeProblem: Equatable {
    /// What's said, with what to do.
    let said: String
    /// The folder Show in Finder selects; none when there's nothing to
    /// change there.
    var folder: URL?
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

    /// Deletes the person's take `id`: its recording to the Trash first,
    /// then its row, so a take whose recording can't be moved stays
    /// listed, said with why; one whose recording is missing goes all the
    /// same. Edit › Undo puts it back.
    func deleteTake(_ id: UUID) {
        guard let person else { return }
        do {
            let rows = try journal.takes(of: song.id, recordedBy: person)
            guard let facts = rows.first(where: { $0.id == id }) else { return loadTakes() }
            let trashed = try TakeFiles.trash(
                id, recordedBy: person.id, in: song.folder, by: AppTrash.moveItem)
            try forget(facts, recordedBy: person, trashedAs: trashed)
            takeProblem = nil
            takesUndo.offer(Self.deleteTakeName) { [weak self] in
                self?.putBack(facts, from: trashed)
            }
        } catch let failure as LibraryProblems.TakeFolderFailure {
            takeProblem = TakeProblem(
                said: "Couldn't delete the take. "
                    + failure.whatToDo(song: song.name, then: "try again"),
                folder: failure.folderToShow)
        } catch {
            takeProblem = TakeProblem(said: "Couldn't delete the take. Try again.")
        }
        loadTakes()
    }

    /// What Edit › Undo and Redo name a take's Delete.
    private static let deleteTakeName = "Delete Take"

    /// Deletes the row of the take `facts`, `person`'s, its recording in
    /// the Trash at `trashed`: one the journal refuses gets its recording
    /// back, so it stays listed and plays.
    private func forget(
        _ facts: TakeFacts, recordedBy person: Person, trashedAs trashed: URL?
    )
        throws
    {
        do {
            try journal.deleteTake(facts.id, recordedBy: person)
        } catch {
            if let trashed {
                do {
                    try TakeFiles.putBack(
                        trashed, as: facts.id, recordedBy: person.id, in: song.folder)
                } catch {
                    // Left in the Trash: the take is listed as missing,
                    // and Finder's Put Back returns its recording.
                }
            }
            throw error
        }
    }

    /// Puts the take `facts` back, as Edit › Undo of its Delete: its row,
    /// then its recording from the Trash at `trashed`, if it had one, so
    /// a recording that can't come back leaves the take listed as
    /// missing, never a recording unlisted. Redo deletes it again.
    private func putBack(_ facts: TakeFacts, from trashed: URL?) {
        guard let person else { return }
        do {
            try journal.addTake(facts, of: song.id, recordedBy: person)
            if let trashed {
                try TakeFiles.putBack(trashed, as: facts.id, recordedBy: person.id, in: song.folder)
            }
            takeProblem = nil
            takesUndo.offer(Self.deleteTakeName) { [weak self] in self?.deleteTake(facts.id) }
        } catch let failure as LibraryProblems.TakeFolderFailure {
            takeProblem = TakeProblem(
                said: "Couldn't put the take's recording back from the Trash. "
                    + failure.whatToDo(song: song.name, then: "choose File › Put Back in Finder"),
                folder: failure.folderToShow)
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
