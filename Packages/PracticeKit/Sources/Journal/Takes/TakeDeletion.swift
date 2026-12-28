import Foundation
import PracticeVocabulary

/// A take deleted, for Edit › Undo to put back: its row as it was, and
/// where its recording went in the Trash; nil for a recording gone
/// already.
public struct DeletedTake: Equatable, Sendable {
    /// What its row kept.
    public let facts: TakeFacts
    /// Where its recording is in the Trash, if it had one.
    public let trashed: URL?
}

/// Deleting a person's take of a song, and Edit › Undo of it, in the
/// order that keeps every recording listed: the recording goes before
/// the row, and comes back after it. So no row outlives its recording
/// but one whose recording went outside the app, which the takes list
/// shows as missing, with Delete; and a recording that can't go, or
/// can't come back, leaves its take listed. The recording's moves are
/// the app's take files' (`TakeFiles`), passed in, as a test's never
/// reach the Mac's Trash.
@MainActor
public struct TakeDeletion {
    /// How Edit › Undo of a delete went.
    public enum Undone: Equatable, Sendable {
        /// The take is listed again, its recording back where it was,
        /// or, gone already as it was deleted, missing as it was.
        case putBack
        /// The Trash was emptied meanwhile: the recording is gone for
        /// good, so the take isn't listed again.
        case recordingDeleted
    }

    private let journal: Journal
    private let person: Person

    /// Deletes `person`'s takes, kept in `journal`.
    public init(recordedBy person: Person, in journal: Journal) {
        self.journal = journal
        self.person = person
    }

    /// Deletes the take `facts`: its recording to the Trash by
    /// `moveToTrash`, which says where it went, or nil for one gone
    /// already, then its row. A recording that can't go throws, and the
    /// take stays listed. A row the journal refuses gets its recording
    /// back by `putBack`, and stays listed and plays, as it was; what
    /// the journal threw is thrown.
    public func trash(
        _ facts: TakeFacts, by moveToTrash: () throws -> URL?,
        puttingBackBy putBack: (URL) throws -> Bool
    ) throws -> DeletedTake {
        let trashed = try moveToTrash()
        do {
            try journal.deleteTake(facts.id, recordedBy: person)
        } catch {
            if let trashed { giveBack(trashed, by: putBack) }
            throw error
        }
        return DeletedTake(facts: facts, trashed: trashed)
    }

    /// Deletes the take `facts` for good, on a drive with no Trash: its
    /// recording by `deleteRecording`, then its row. A recording that
    /// can't be deleted throws, and the take stays listed; a row the
    /// journal refuses throws too, its take listed as missing, which
    /// Delete removes.
    public func delete(_ facts: TakeFacts, by deleteRecording: () throws -> Void) throws {
        try deleteRecording()
        try journal.deleteTake(facts.id, recordedBy: person)
    }

    /// Puts the take `deleted` back as Edit › Undo of its delete, as one
    /// of `song`'s: its row, then its recording from the Trash by
    /// `putBack`, which says whether one was there to come back. A
    /// recording that can't come back throws, its take listed as
    /// missing, never a recording unlisted. One the Trash lost meanwhile
    /// takes the row back out: nothing would ever play.
    public func putBack(
        _ deleted: DeletedTake, of song: SongID, by putBack: (URL) throws -> Bool
    ) throws -> Undone {
        try journal.addTake(deleted.facts, of: song, recordedBy: person)
        guard let trashed = deleted.trashed, try !putBack(trashed) else { return .putBack }
        try journal.deleteTake(deleted.facts.id, recordedBy: person)
        return .recordingDeleted
    }

    /// Puts the recording at `trashed` back by `putBack`, as its row
    /// stays. One that can't come back stays in the Trash, its take
    /// listed as missing, and the journal's refusal is what's said.
    private func giveBack(_ trashed: URL, by putBack: (URL) throws -> Bool) {
        do {
            _ = try putBack(trashed)
        } catch {
            // Left in the Trash: the take is listed as missing, and
            // Finder's Put Back returns its recording.
        }
    }
}
