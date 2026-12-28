import Foundation

/// Why writing a file failed, as the person can put it right: the disk
/// full, the folder not to be changed, or anything else. Read from what
/// the write threw, under whatever wraps the file system's error.
public enum FileWriteFailure: Equatable, Sendable {
    /// The disk filled up.
    case diskFull
    /// The folder can't be written in: locked, without permission, or on
    /// a read-only drive.
    case notAllowed
    /// Anything else.
    case other

    /// Why a write that threw `error` failed.
    public init(_ error: any Error) {
        switch error {
        case let error as CocoaError where error.code == .fileWriteOutOfSpace: self = .diskFull
        case let error as POSIXError where error.code == .ENOSPC: self = .diskFull
        case let error as CocoaError
        where [.fileWriteNoPermission, .fileWriteVolumeReadOnly].contains(error.code):
            self = .notAllowed
        case let error as POSIXError where [.EACCES, .EPERM, .EROFS].contains(error.code):
            self = .notAllowed
        default: self = Self.named(by: error as NSError)
        }
    }

    /// Why a Core Audio error, or the error under it, failed a write.
    private static func named(by error: NSError) -> FileWriteFailure {
        if coreAudioDomains.contains(error.domain), let failure = coreAudioFailures[error.code] {
            return failure
        }
        guard let underlying = error.userInfo[NSUnderlyingErrorKey] as? any Error else {
            return .other
        }
        return FileWriteFailure(underlying)
    }

    /// Where Core Audio says why a file couldn't be written: AVFoundation's
    /// wrapper, and the status codes it passes on.
    private static let coreAudioDomains: Set = [
        "com.apple.coreaudio.avfaudio", NSOSStatusErrorDomain,
    ]

    /// Core Audio's file errors are Carbon's: the permission error (-54),
    /// which a locked folder throws, the write permission error (-61), a
    /// locked volume's (-46), and a full disk's (-34).
    private static let coreAudioFailures: [Int: FileWriteFailure] = [
        -34: .diskFull, -54: .notAllowed, -61: .notAllowed, -46: .notAllowed,
    ]
}
