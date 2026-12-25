import Foundation
import PracticeVocabulary
import SwiftData

/// The part of a song's tab each person shows, kept in their setup of it
/// with the tab it was chosen from, so a tab adopted since, another file
/// with other parts, shows its first.
extension Journal {
    /// The part of `song`'s tab `person` shows, by its position in the
    /// file: the one they chose, if chosen from the tab the song has now;
    /// else the first, 0.
    public func tabPart(of song: SongID, for person: Person) throws -> Int {
        guard let setup = try existingSetup(of: song, for: person),
            let tabID = setup.tabID, let part = setup.tabPart, tabID == setup.song.tabID
        else { return 0 }
        return part
    }

    /// Keeps `part`, by its position in the file, as the part `person`
    /// shows of the tab `tabID` of `song`; no other part of their setup
    /// changes. Throws ``Failure/songUnknown`` for a song not ready, and
    /// ``Failure/personBeingRemoved`` for someone being removed.
    public func setTabPart(
        _ part: Int, ofTab tabID: UUID, of song: SongID, for person: Person
    ) throws {
        try write {
            let setup = try setup(of: song, for: person)
            setup.tabID = tabID
            setup.tabPart = max(part, 0)
        }
    }
}
