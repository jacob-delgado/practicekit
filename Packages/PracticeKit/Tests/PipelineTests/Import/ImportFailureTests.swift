import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Separation
import Testing

struct ImportFailureTests {
    private let file = URL(fileURLWithPath: "/Music/Harbor Road.m4a")

    @Test(arguments: [
        (SongImporter.Failure.unreadable as any Error, ImportFailure.unreadable),
        (StemSeparator.Failure.emptyAudio, .silent),
        (StemSeparator.Failure.modelUnavailable, .modelUnavailable),
        (SeparationModel.Failure.notReady, .unexpected),
        (SongImporter.Failure.missing, .missing),
        (SongImporter.Failure.libraryGone, .libraryGone),
        (SongImporter.Failure.songInTheTrash, .songInTheTrash),
        (SongImporter.Failure.songGone("Song", now: nil), .songGone("Song", now: nil)),
        (StemSeparator.Failure.separationFailed, .unexpected),
        (CocoaError(.fileWriteOutOfSpace), .diskFull), (POSIXError(.ENOSPC), .diskFull),
    ])
    func anImportsErrorSaysWhyItFailed(error: any Error, failure: ImportFailure) {
        // Act & Assert
        #expect(ImportFailure(error) == failure)
    }

    /// A song protected as Apple Music's are can't be read, whatever is
    /// tried: said as it is added, with what to import instead, and never
    /// offered again.
    @Test func aProtectedSongIsRefusedAsItIsAddedSayingWhatToImport() throws {
        // Arrange
        var queue = ImportQueue()
        let protected = URL(fileURLWithPath: "/Music/Harbor Road.M4P")

        // Act
        queue.add([protected, file]) { _ in nil }

        // Assert
        let refused = try #require(queue.items.first)
        #expect(queue.items.map(\.status) == [.failed(.protected), .waiting])
        #expect(!refused.status.canImportAgain)
        #expect(
            ImportFailure.protected.explanation(naming: refused.again)
                == "This song is protected, as songs from Apple Music are, so PracticeKit can't read it. Import a copy you own, such as an MP3 or a song bought from the iTunes Store."
        )
    }

    /// A file PracticeKit can never import says what to try instead, as
    /// its row offers only Remove from List.
    @Test(arguments: [
        (
            ImportFailure.unreadable,
            "This file isn't audio PracticeKit can read. Try another copy of the song, such as "
                + "one saved as M4A or MP3."
        ),
        (
            .silent,
            "This file has no sound in it. Check that it's the file you meant, or choose "
                + "another."
        ),
    ])
    func aFileThatCantBeImportedSaysWhatToTryInstead(failure: ImportFailure, sentence: String) {
        // Act
        let said = failure.explanation(naming: .importAgain)

        // Assert
        #expect(said == sentence)
    }

    @Test(arguments: [
        ImportFailure.missing, .diskFull, .libraryGone, .modelUnavailable, .unexpected,
    ])
    func aSongInTheLibraryIsToldToSeparateAgain(failure: ImportFailure) throws {
        // Arrange: a song the library has, separated again
        var queue = ImportQueue()
        queue.add([file]) { _ in "Harbor Road" }
        let song = try #require(queue.items.first)
        try queue.importAgain(song.id)
        _ = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: failure)

        // Assert
        let failed = try #require(queue.items.first)
        let sentence = failure.explanation(naming: failed.again)
        #expect(failed.again == .separateAgain(song: "Harbor Road"))
        #expect(sentence.contains("Separate Again"))
        #expect(!sentence.contains("Import Again"))
    }

    @Test(arguments: [
        ImportFailure.missing, .diskFull, .modelUnavailable, .unexpected,
    ])
    func aSongNotInTheLibraryIsToldToImportAgain(failure: ImportFailure) throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([file]) { _ in nil }
        let song = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: failure)

        // Assert
        let failed = try #require(queue.items.first)
        #expect(failed.again == .importAgain)
        #expect(failure.explanation(naming: failed.again).contains("Import Again"))
    }

    @Test func voiceOverSaysASongInTheLibraryCouldntBeSeparatedAgain() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([file]) { _ in "Harbor Road" }
        let song = try #require(queue.items.first)
        try queue.importAgain(song.id)
        _ = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: .diskFull)

        // Assert
        let failed = try #require(queue.items.first)
        #expect(
            failed.announcement(of: .diskFull)
                == "Harbor Road couldn't be separated again. There isn't enough free space on the disk for this song. Make room, then choose Separate Again."
        )
    }

    @Test func voiceOverSaysASongNotInTheLibraryCouldntBeImported() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([file]) { _ in nil }
        let song = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: .diskFull)

        // Assert
        let failed = try #require(queue.items.first)
        #expect(
            failed.announcement(of: .diskFull)
                == "Harbor Road couldn't be imported. There isn't enough free space on the disk for this song. Make room, then choose Import Again."
        )
    }

    /// A song imported, wholly or but for its artwork, is in the library's
    /// songs, ready, and the notification a person asked for says so: a
    /// fixed title, in title case as the HIG asks, the song named in its
    /// sentence, where a long title can't push the words out of sight.
    @Test(arguments: [
        ImportEnding.imported(Self.harborRoad),
        .partlyImported(
            Self.harborRoad,
            without: .artwork(of: SongID(), because: .unwritable, tried: .withTheTracks)),
    ])
    func aSongInTheLibraryIsNotifiedReady(ending: ImportEnding) {
        // Act
        let notice = ending.notice

        // Assert
        #expect(
            notice
                == ImportNotice(title: "Ready to Practice", body: "Harbor Road is in your library.")
        )
    }

    /// A new song whose tracks are in, but the journal couldn't mark it
    /// ready, isn't listed until Try Again opens the practice history:
    /// the notification never says it is in the library.
    @Test func aSongNotYetListedIsNotifiedAsNotYetAdded() throws {
        // Act
        let notice = try #require(
            ImportEnding.partlyImported(Self.harborRoad, without: .details).notice)

        // Assert
        #expect(notice.title == "Not Added to Your Songs Yet")
        #expect(
            notice.body
                == "Harbor Road was separated, but it can't be added to your songs until your "
                + "practice history can be saved. Open PracticeKit and click Try Again.")
        #expect(!notice.body.contains("in your library"))
    }

    /// An import stopped, which the person did, or failed, which its row
    /// says, notifies nothing.
    @Test(arguments: [ImportEnding.stopped, .failed(.diskFull)])
    func anImportNotInTheLibraryNotifiesNothing(ending: ImportEnding) {
        // Act & Assert
        #expect(ending.notice == nil)
    }

    /// Why a song's artwork wasn't saved with its new tracks, as its row
    /// says before Save Artwork Again is pressed: that the tracks are in,
    /// why the artwork isn't, and what to do.
    @Test(arguments: [
        (
            SongImporter.ArtworkFailure.diskFull,
            "The new tracks are in, but its artwork wasn't saved. There isn't enough free space "
                + "on your library's disk for it. Make room, then choose Save Artwork Again."
        ),
        (
            .unwritable,
            "The new tracks are in, but its artwork wasn't saved. It couldn't be written in your "
                + "library. Check that your library's folder opens in Finder (Settings › Library "
                + "› Show in Finder). If it's on an external drive, check that the drive is "
                + "connected. Then choose Save Artwork Again."
        ),
    ])
    func artworkUnsavedWithTheTracksSaysWhyAndWhatToDo(
        failure: SongImporter.ArtworkFailure, sentence: String
    ) {
        // Act
        let said = SongImporter.Unsaved.artwork(
            of: SongID(), because: failure, tried: .withTheTracks
        ).explanation

        // Assert
        #expect(said == sentence)
    }

    /// Each reason Save Artwork Again didn't save a song's artwork, and
    /// what its row says: the result first, so a press that failed
    /// never looks as if nothing happened, then why, and what to do,
    /// where anything helps.
    private static let artworkStillUnsaved: [(SongImporter.ArtworkFailure, String)] = [
        (
            .missing,
            "Its artwork still wasn't saved. PracticeKit can't find this file. If it's on a disk "
                + "that was disconnected, connect it, then choose Save Artwork Again."
        ),
        (
            .unreadable,
            "Its artwork still wasn't saved. This file couldn't be read just now. Choose Save "
                + "Artwork Again to try once more."
        ),
        (
            .noArtwork,
            "Its artwork still wasn't saved. This file has no artwork PracticeKit can read. The "
                + "song plays as it is, and Clear Finished takes it off this list. To add some, "
                + "choose Song › Choose Artwork…, or turn on Look up missing artwork in "
                + "Settings › General."
        ),
        (
            .libraryGone,
            "Its artwork still wasn't saved. PracticeKit can't reach your library. If it's on an "
                + "external drive, connect the drive, then choose Save Artwork Again."
        ),
        (
            .songInTheTrash,
            "Its artwork still wasn't saved. The song was moved to the Trash. Put it back (choose "
                + "it in the sidebar's Trash, then Song › Put Back), then choose Save Artwork Again."
        ),
        (
            .songGone,
            "Its artwork still wasn't saved. The song was moved out of your library or deleted. "
                + "Choose Import Again to import this file as a new song."
        ),
        (
            .diskFull,
            "Its artwork still wasn't saved. There isn't enough free space on your library's "
                + "disk for it. Make room, then choose Save Artwork Again."
        ),
        (
            .unwritable,
            "Its artwork still wasn't saved. It couldn't be written in your library. Check that "
                + "your library's folder opens in Finder (Settings › Library › Show in Finder). "
                + "If it's on an external drive, check that the drive is connected. Then choose "
                + "Save Artwork Again."
        ),
    ]

    @Test(arguments: artworkStillUnsaved)
    func artworkStillUnsavedSaysSoFirstThenWhyAndWhatToDo(
        failure: SongImporter.ArtworkFailure, sentence: String
    ) {
        // Act
        let said = SongImporter.Unsaved.artwork(of: SongID(), because: failure, tried: .again)
            .explanation

        // Assert
        #expect(said == sentence)
    }

    /// VoiceOver says how Save Artwork Again went as it ends, the song
    /// named first, as an import's end is said.
    @Test(arguments: [
        (
            ImportRunner.ArtworkAnswer.saved(song: "Harbor Road"),
            "Harbor Road: its artwork is saved."
        ),
        (
            .unsaved(song: "Harbor Road", because: .diskFull),
            "Harbor Road: its artwork still wasn't saved. There isn't enough free space on your "
                + "library's disk for it. Make room, then choose Save Artwork Again."
        ),
    ])
    func howSaveArtworkAgainWentIsAnnounced(answer: ImportRunner.ArtworkAnswer, said: String) {
        // Act & Assert
        #expect(answer.announcement == said)
    }

    private static let harborRoad = SavedSong(
        folder: URL(filePath: "/Library/Songs/1", directoryHint: .isDirectory),
        title: "Harbor Road",
        stems: StemFiles(
            in: URL(filePath: "/Library/Songs/1/stems-1", directoryHint: .isDirectory),
            storedGain: nil))

    /// Each way a song can leave as it is imported, and what is said.
    private static let whereItWent: [(ImportFailure, String)] = [
        (
            ImportFailure.songInTheTrash,
            "The song was moved to the Trash while PracticeKit made its tracks, so the new "
                + "tracks weren't saved. Choose Import Again to import this file as a new song."
        ),
        (
            .songGone("Harbor Road", now: URL(fileURLWithPath: "/Users/me/Desktop/Harbor")),
            "“Harbor Road” was moved out of your library while PracticeKit made its tracks, "
                + "so the new tracks weren't saved. Its folder is now in “Desktop”. Move it back "
                + "into the Songs folder in your library, then choose Import Again."
        ),
        (
            .songGone("Harbor Road", now: nil),
            "“Harbor Road” was moved or deleted while PracticeKit made its tracks, so the new "
                + "tracks weren't saved. Choose Import Again to import this file as a new song."
        ),
        (
            .libraryGone,
            "PracticeKit couldn't reach your library to save this song's new tracks. Check "
                + "that your library's folder opens in Finder (Settings › Library › Show in "
                + "Finder). If it's on an external drive, check that the drive is connected. "
                + "Then choose Import Again."
        ),
    ]

    @Test(arguments: whereItWent)
    func aSongThatLeftAsItWasImportedSaysWhereItWent(failure: ImportFailure, sentence: String) {
        // Act & Assert
        #expect(failure.explanation(naming: .importAgain) == sentence)
    }
}
