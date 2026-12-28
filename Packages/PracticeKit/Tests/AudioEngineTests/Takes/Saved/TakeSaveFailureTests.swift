import AudioEngine
import Foundation
import Testing

/// Why a take wasn't saved, from what its save threw, said with what to
/// do.
struct TakeSaveFailureTests {
    @Test func aTakeSavedAfterItsLibraryWentFailsAsTheLibraryGone() throws {
        // Arrange: the library's songs are gone, as on a drive disconnected
        let library = FileManager.default.temporaryDirectory.appending(
            path: "TakeSaveFailure-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: library) }
        let song = library.appending(path: "Songs/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        try FileManager.default.removeItem(at: library.appending(path: "Songs"))
        let take = Take(samples: [0, 0.5, 0], sourceStart: 0, speed: 1)

        // Act
        #expect(throws: TakeFiles.SaveFailure.libraryGone) {
            _ = try TakeFiles.save(take, recordedBy: UUID(), in: song, sampleRate: 44_100)
        }

        // Assert: nothing made where the library was
        #expect(!FileManager.default.fileExists(atPath: song.path(percentEncoded: false)))
    }

    @Test(arguments: [
        (TakeFiles.SaveFailure.songFolderGone as any Error, TakeFiles.SaveFailure.songFolderGone),
        (TakeFiles.SaveFailure.libraryGone, .libraryGone),
        (CocoaError(.fileWriteOutOfSpace), .diskFull),
        (NSError(domain: NSOSStatusErrorDomain, code: -34), .diskFull),
        (POSIXError(.EACCES), .notAllowed),
        (CocoaError(.fileWriteVolumeReadOnly), .notAllowed),
        (CocoaError(.fileReadUnknown), .unexpected),
    ])
    func aFailureIsNamedByWhatTheSaveThrew(thrown: any Error, failure: TakeFiles.SaveFailure) {
        // Act
        let named = TakeFiles.SaveFailure(thrown)

        // Assert
        #expect(named == failure)
    }

    /// What each failure says, after the take named.
    private static let explanations: [(TakeFiles.SaveFailure, String)] = [
        (
            TakeFiles.SaveFailure.songFolderGone,
            "couldn't be saved: the song's folder is gone, moved in Finder or to the Trash. Put "
                + "the folder back in your library to record along with it again."
        ),
        (
            TakeFiles.SaveFailure.libraryGone,
            "couldn't be saved: your library's folder can't be found, as its drive is "
                + "disconnected or the folder was moved. Connect the drive, or put the folder "
                + "back, then record it again."
        ),
        (
            TakeFiles.SaveFailure.diskFull,
            "couldn't be saved: your Mac is out of space. Free up some space, then record it "
                + "again."
        ),
        (
            TakeFiles.SaveFailure.notAllowed,
            "couldn't be saved, as your library's folder, or a folder in it, can't be changed: "
                + "it's locked, you can't write to it, or its drive is read-only. Check with "
                + "File › Get Info in Finder, then record it again."
        ),
        (
            TakeFiles.SaveFailure.unexpected,
            "couldn't be saved. Check that your Mac has free space and your library's drive is "
                + "connected, then record it again."
        ),
    ]

    @Test(arguments: explanations)
    func eachFailureSaysWhatToDo(failure: TakeFiles.SaveFailure, explanation: String) {
        // Act
        let said = failure.explanation

        // Assert
        #expect(said == explanation)
    }
}
