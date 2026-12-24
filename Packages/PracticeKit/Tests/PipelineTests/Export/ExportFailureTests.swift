import Foundation
import Pipeline
import Testing

/// Why a song wasn't exported, from what its export threw, said with
/// what to do.
struct ExportFailureTests {
    @Test(arguments: [
        (CocoaError(.fileWriteOutOfSpace) as any Error, ExportFailure.diskFull),
        (POSIXError(.ENOSPC), .diskFull),
        (CocoaError(.fileWriteNoPermission), .notAllowed),
        (CocoaError(.fileWriteVolumeReadOnly), .notAllowed),
        (POSIXError(.EACCES), .notAllowed),
        (POSIXError(.EROFS), .notAllowed),
        (SongExporter.Failure.mixesNotRead, .mixesNotRead),
        (SongExporter.Failure.songGone, .songGone),
        (SongExporter.Failure.songChanged, .songChanged(.noneMade)),
        (
            SongExporter.Interrupted(
                done: 3, kept: (1...3).map { URL(filePath: "/mixes/\($0).flac") }, total: 8,
                cause: CocoaError(.fileWriteOutOfSpace)),
            .diskFull
        ),
        (SongExporter.Failure.noStems, .unexpected),
        (NSError(domain: "com.apple.coreaudio.avfaudio", code: -54), .notAllowed),
        (NSError(domain: NSOSStatusErrorDomain, code: -34), .diskFull),
    ])
    func aFailureIsNamedByWhatWasThrown(thrown: any Error, failure: ExportFailure) {
        // Act
        let named = ExportFailure(thrown)

        // Assert
        #expect(named == failure)
    }

    /// Core Audio and AVFoundation wrap the file system's error in their
    /// own: the cause underneath names it.
    @Test func aFullDiskUnderAnotherErrorIsStillAFullDisk() {
        // Arrange
        let wrapped = NSError(
            domain: "com.apple.coreaudio.avfaudio", code: 28,
            userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC) as NSError])

        // Act
        let named = ExportFailure(wrapped)

        // Assert
        #expect(named == .diskFull)
    }

    @Test func eachSentenceNamesTheSongAndWhatToDo() {
        // Arrange
        let failures: [ExportFailure] = [
            .mixesNotRead, .songGone, .songChanged(.noneMade), .songChanged(.inTheTrash),
            .songChanged(.setAside), .diskFull, .notAllowed, .unexpected,
        ]

        // Act
        let sentences = failures.map { $0.explanation(for: "Harbor Road") }

        // Assert: the song named, and no two alike
        #expect(sentences.allSatisfy { $0.contains("Harbor Road") })
        #expect(Set(sentences).count == failures.count)
    }

    /// A mixes folder that can't be read says where to look, step by
    /// step, as every library that can't be reached does: most are on the
    /// Mac itself, so a drive is named only as an if.
    @Test func anUnreadMixesFolderSaysHowToCheckTheLibrary() {
        // Act
        let sentence = ExportFailure.mixesNotRead.explanation(for: "Harbor Road")

        // Assert
        #expect(
            sentence
                == "Harbor Road's mixes folder couldn't be read, so it wasn't exported. Check "
                + "that your library's folder opens in Finder (Settings › Library › Show in "
                + "Finder). If it's on an external drive, check that the drive is connected. "
                + "Then export again.")
    }

    /// A song that failed partway says how far it got, the mixes made
    /// first being kept, before what to do.
    @Test func aSongThatFailedPartwaySaysHowFarItGot() {
        // Act
        let sentence = ExportFailure.diskFull.explanation(for: "Harbor Road", made: 3, of: 8)

        // Assert
        #expect(
            sentence
                == "Harbor Road couldn't be exported because your Mac is out of space. 3 of its "
                + "8 mixes were made, and are kept. Free up some space, then export again.")
    }

    /// A song separated again, or moved to the Trash, as it exported is
    /// told to be exported again, never imported.
    @Test(arguments: [ExportFailure.songChanged(.inTheTrash), .songGone])
    func aSongChangedOrGoneIsntToldToImportAgain(failure: ExportFailure) {
        // Act
        let sentence = failure.explanation(for: "Harbor Road")

        // Assert
        #expect(!sentence.localizedCaseInsensitiveContains("import"))
        #expect(sentence.localizedCaseInsensitiveContains("export it again"))
    }

    /// A copy's failure says what to do with the button there is: on a
    /// Mac, a button is clicked.
    @Test(arguments: [
        (
            CocoaError(.fileWriteOutOfSpace),
            "The mixes of Harbor Road couldn't be copied, as the disk “Practice Mixes” is on is "
                + "full. Free up some space on it, then click Copy Mixes To… again."
        ),
        (
            CocoaError(.fileReadUnknown),
            "The mixes of Harbor Road couldn't be copied. Click Copy Mixes To… to try again."
        ),
    ])
    func aFailedCopySaysWhichButtonToClick(error: CocoaError, sentence: String) {
        // Arrange
        let folder = URL(filePath: "/Users/someone/Practice Mixes")

        // Act
        let said = MixesCopy.explanation(of: error, for: "Harbor Road", in: folder)

        // Assert
        #expect(said == sentence)
    }
}
