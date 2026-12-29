import Foundation
import SwiftData

extension Journal {
    /// Where a journal is kept.
    public enum Storage: Sendable {
        /// In `folder`, the journal's own: its store, the store's log
        /// files and its version file, and nothing else.
        case folder(URL)
        /// In memory, gone with the journal: for previews and tests.
        case inMemory
    }

    /// Why a journal kept in a folder couldn't open. Each leaves the
    /// folder as it found it.
    public enum OpenFailure: Error, Equatable, Sendable {
        /// A newer PracticeKit used it: its version is above this build's,
        /// or it holds a stored enum's value this build has no case for.
        case newer
        /// Part of it is missing: a log of the store's with no store, or
        /// an empty store with a log that isn't.
        case incomplete
        /// The Mac won't let it be opened as it stands.
        case unavailable(Unavailability)
        /// It couldn't be opened, for no reason the journal can name: its
        /// version file couldn't be read, or SwiftData refused the store.
        case couldNotOpen
    }

    /// What stands in the way of a journal's folder.
    public enum Unavailability: Equatable, Sendable {
        /// Under 100 MB free on its disk.
        case full
        /// The folder, or a file in it, can't be read or written.
        case noPermission
        /// The item at the URL is in the way: a folder where one of the
        /// journal's files goes, or a file where its folder goes.
        case inTheWay(URL)
    }

    /// What stands in the way of using the journal kept in `folder`, by the
    /// checks an open makes, reading none of it: as after a save failed.
    nonisolated public static func whyUnavailable(in folder: URL) -> Unavailability? {
        StoreFolder(folder).whyUnavailable()
    }

    /// The container for `storage`: in memory, or the folder's store, as
    /// it stands `now`: a setting aside a launch cut short finished, then
    /// the store checked and opened read-only before it opens to save.
    static func container(
        for storage: Storage, at now: Date
    ) throws(OpenFailure) -> ModelContainer {
        switch storage {
        case .inMemory:
            do {
                return try ModelContainer(
                    for: schema,
                    configurations: ModelConfiguration(
                        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            } catch {
                throw .couldNotOpen
            }
        case .folder(let folder):
            try SetAside(folder).finishUnfinished()
            return try StoreFolder(folder).open(schema, as: currentVersion, at: now)
        }
    }

    /// Start Over: the journal kept in `folder`, if it opens
    /// now; else, but on a full disk, which a new journal needs room on
    /// too, a new journal in its place, the one that wouldn't open set
    /// aside beside it (`Journal (set aside <when>)`), never deleted. If
    /// the new one fails to open, the old one is put back, and the new
    /// one's failure thrown.
    public static func startingNew(
        in folder: URL, beforeSaving: @escaping @MainActor () throws -> Void = {},
        now: Date = .now
    ) throws(OpenFailure) -> Journal {
        do {
            return try Journal(storage: .folder(folder), beforeSaving: beforeSaving, now: now)
        } catch .unavailable(.full) {
            throw .unavailable(.full)
        } catch {
            let container = try SetAside(folder).replace(because: .chosen, at: now) {
                () throws(OpenFailure) in
                try StoreFolder(folder).open(schema, as: currentVersion, at: now)
            }
            return Journal(container: container, beforeSaving: beforeSaving)
        }
    }

    /// This build's version file.
    private static var currentVersion: VersionFile {
        VersionFile(
            version: schemaVersion, shape: shape.fingerprint, values: knownValuesFingerprint)
    }

    /// Lets go of SwiftData's record of changes made before `cutoff`.
    /// Nothing reads it, and kept whole it would outgrow the journal.
    func trimHistory(before cutoff: Date) {
        let old = HistoryDescriptor<DefaultHistoryTransaction>(
            predicate: #Predicate { $0.timestamp < cutoff })
        do {
            try context.deleteHistory(old)
        } catch {
            // Housekeeping only: the journal is whole without it, and the
            // next open trims again.
            return
        }
    }
}
