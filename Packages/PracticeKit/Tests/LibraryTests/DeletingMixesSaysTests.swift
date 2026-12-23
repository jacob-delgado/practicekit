import Foundation
import Library
import Testing

/// What the question before deleting a song's mixes says they come to:
/// those Export can make again deleted, and those made before the song
/// was separated again, which it can't, said apart, going to the Trash
/// or, on a drive without one, deleted for good.
struct DeletingMixesSaysTests {
    private static let megabytes: Int64 = 1_000_000

    private static func size(_ bytes: Int64) -> String { bytes.formatted(.fileSize) }

    /// A song's mixes taking `mixes` bytes, `aside` of them put aside in
    /// `count` mixes.
    private static func storage(
        mixes: Int64, aside count: Int = 0, bytes aside: Int64 = 0
    )
        -> SongStorage
    {
        SongStorage(
            stems: 0, mixes: mixes,
            earlierMixes: SongStorage.EarlierMixes(files: count, bytes: aside))
    }

    @Test(arguments: [true, false])
    func mixesExportCanMakeAgainAreSaidSo(hasTrash: Bool) {
        // Arrange
        let storage = Self.storage(mixes: 310 * Self.megabytes)

        // Act
        let said = storage.deletingMixesSays(hasTrash: hasTrash)

        // Assert
        #expect(
            said == "This frees \(Self.size(310 * Self.megabytes)). Export can make them again.")
    }

    @Test func mixesAsideGoToTheTrashWhereTheDriveHasOne() {
        // Arrange: 30 MB of the 310 aside, in 8 mixes
        let storage = Self.storage(
            mixes: 310 * Self.megabytes, aside: 8, bytes: 30 * Self.megabytes)

        // Act
        let said = storage.deletingMixesSays(hasTrash: true)

        // Assert: what is deleted frees its space now; the Trash, once emptied
        #expect(
            said
                == "This frees \(Self.size(280 * Self.megabytes)). Export can make the song's "
                + "mixes again, but not the 8 in “Earlier mixes”, made from its tracks before "
                + "you separated it again: they go to the Trash in Finder.")
    }

    @Test func mixesAsideAreDeletedForGoodOnADriveWithoutATrash() {
        // Arrange: one mix aside
        let storage = Self.storage(mixes: 310 * Self.megabytes, aside: 1, bytes: 4 * Self.megabytes)

        // Act
        let said = storage.deletingMixesSays(hasTrash: false)

        // Assert
        #expect(
            said
                == "This frees \(Self.size(310 * Self.megabytes)). Export can make the song's "
                + "mixes again, but not the one in “Earlier mixes”, made from its tracks before "
                + "you separated it again: it's deleted for good, as this drive has no Trash.")
    }

    /// With no mixes Export can make again, only those aside are said.
    @Test(arguments: [true, false])
    func onlyMixesAsideAreSaidAlone(hasTrash: Bool) {
        // Arrange
        let storage = Self.storage(mixes: 30 * Self.megabytes, aside: 8, bytes: 30 * Self.megabytes)

        // Act
        let said = storage.deletingMixesSays(hasTrash: hasTrash)

        // Assert
        let aside =
            "The 8 mixes in “Earlier mixes”, made from the song's tracks before you separated "
            + "it again,"
        let size = Self.size(30 * Self.megabytes)
        #expect(
            said
                == (hasTrash
                    ? "\(aside) go to the Trash in Finder, which frees \(size) once it's emptied. "
                        + "Export can't make them again."
                    : "This frees \(size). \(aside) are deleted for good, as this drive has no "
                        + "Trash. Export can't make them again."))
    }
}
