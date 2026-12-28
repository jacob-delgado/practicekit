import Foundation
import Library
import Testing

/// Why writing a file failed, read from what the write threw, as the
/// person can put it right.
struct FileWriteFailureTests {
    @Test(arguments: [
        (CocoaError(.fileWriteOutOfSpace) as any Error, FileWriteFailure.diskFull),
        (POSIXError(.ENOSPC), .diskFull),
        (CocoaError(.fileWriteNoPermission), .notAllowed),
        (CocoaError(.fileWriteVolumeReadOnly), .notAllowed),
        (POSIXError(.EACCES), .notAllowed),
        (POSIXError(.EPERM), .notAllowed),
        (POSIXError(.EROFS), .notAllowed),
        (NSError(domain: "com.apple.coreaudio.avfaudio", code: -54), .notAllowed),
        (NSError(domain: NSOSStatusErrorDomain, code: -61), .notAllowed),
        (NSError(domain: NSOSStatusErrorDomain, code: -46), .notAllowed),
        (NSError(domain: NSOSStatusErrorDomain, code: -34), .diskFull),
        (CocoaError(.fileReadUnknown), .other),
    ])
    func aFailureIsNamedByWhatWasThrown(thrown: any Error, failure: FileWriteFailure) {
        // Act
        let named = FileWriteFailure(thrown)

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
        let named = FileWriteFailure(wrapped)

        // Assert
        #expect(named == .diskFull)
    }
}
