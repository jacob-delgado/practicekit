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
            .tuningDamaged(setAside: "transpose.damaged.txt"), .tuningUnread, .mixesNotRead,
            .songGone, .diskFull, .notAllowed, .unexpected,
        ]

        // Act
        let sentences = failures.map { $0.explanation(for: "Harbor Road") }

        // Assert: the song named, and no two alike
        #expect(sentences.allSatisfy { $0.contains("Harbor Road") })
        #expect(Set(sentences).count == failures.count)
    }
}
