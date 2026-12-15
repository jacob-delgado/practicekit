import Foundation
import Library

/// Why a song wasn't exported, to say so with what to do. One song's
/// failure doesn't stop the rest.
public enum ExportFailure: Error, Equatable, Sendable {
    /// Its tuning file was damaged, and set aside beside the song as
    /// `setAside`.
    case tuningDamaged(setAside: String)
    /// Its tuning couldn't be read: its drive gone, or the file locked.
    case tuningUnread
    /// Its mixes folder couldn't be read, so what is in it is unknown.
    case mixesNotRead
    /// Its folder is gone: moved to the Trash as the export ran, or on a
    /// drive since disconnected.
    case songGone
    /// Its tracks were made again as it exported, by Separate Again: the
    /// mixes made from the earlier ones are put aside.
    case songChanged
    /// The library's disk filled up.
    case diskFull
    /// Its folder can't be written in: locked, or on a read-only drive.
    case notAllowed
    /// Anything else, as its stems gone or damaged: importing it again
    /// makes them again.
    case unexpected

    /// Why an export that threw `error` failed: the file system's cause
    /// where there is one, under whatever wraps it.
    public init(_ error: any Error) {
        switch error {
        case let failure as ExportFailure: self = failure
        case let interrupted as SongExporter.Interrupted: self = ExportFailure(interrupted.cause)
        case SongExporter.Failure.mixesNotRead: self = .mixesNotRead
        case SongExporter.Failure.songGone: self = .songGone
        case SongExporter.Failure.songChanged: self = .songChanged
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

    /// Why a file system or Core Audio error, or the error under it,
    /// failed an export.
    private static func named(by error: NSError) -> ExportFailure {
        if coreAudioDomains.contains(error.domain), let failure = coreAudioFailures[error.code] {
            return failure
        }
        guard let underlying = error.userInfo[NSUnderlyingErrorKey] as? any Error else {
            return .unexpected
        }
        return ExportFailure(underlying)
    }

    /// Where Core Audio says why a file couldn't be written: AVFoundation's
    /// wrapper, and the status codes it passes on.
    private static let coreAudioDomains: Set = [
        "com.apple.coreaudio.avfaudio", NSOSStatusErrorDomain,
    ]

    /// Core Audio's file errors are Carbon's: the permission error (-54),
    /// which a locked mixes folder throws, the write permission error
    /// (-61), a locked volume's (-46), and a full disk's (-34).
    private static let coreAudioFailures: [Int: ExportFailure] = [
        -34: .diskFull, -54: .notAllowed, -61: .notAllowed, -46: .notAllowed,
    ]

    /// Why a song whose tuning couldn't be read, throwing `error`, wasn't
    /// exported.
    init(tuningUnread error: any Error) {
        if case SongFile.Failure.damaged(let name) = error {
            self = .tuningDamaged(setAside: name)
        } else {
            self = .tuningUnread
        }
    }

    /// What happened to `song`, how far it got when `made` of its `total`
    /// mixes were made and kept before, then what to do.
    public func explanation(for song: String, made: Int = 0, of total: Int = 0) -> String {
        let soFar = made > 0 ? " \(made) of its \(total) mixes were made, and are kept." : ""
        return happened(to: song) + soFar + " " + whatToDo
    }

    /// What happened to `song`, in a sentence.
    private func happened(to song: String) -> String {
        switch self {
        case .tuningDamaged: "\(song)'s tuning was damaged, so it wasn't exported."
        case .tuningUnread: "\(song)'s tuning couldn't be read, so it wasn't exported."
        case .mixesNotRead: "\(song)'s mixes folder couldn't be read, so it wasn't exported."
        case .songGone: "\(song) is no longer in your library, so it wasn't exported."
        case .songChanged:
            "\(song) was separated again as it exported, so the mixes made from its earlier "
                + "tracks were moved to the Trash."
        case .diskFull: "\(song) couldn't be exported because your Mac is out of space."
        case .notAllowed:
            "\(song)'s mixes couldn't be written, as its folder can't be changed."
        case .unexpected: "\(song) couldn't be exported."
        }
    }

    /// What to do about it.
    private var whatToDo: String {
        switch self {
        case .tuningDamaged(let name):
            "The damaged file is kept beside the song as \(name). Open the song to set its "
                + "tuning, then export again."
        case .tuningUnread, .mixesNotRead:
            "Check that your library's drive is connected, then export again."
        case .songGone:
            "If it was moved to the Trash by mistake, put it back; if your library's drive "
                + "was disconnected, connect it. Then export it again."
        case .songChanged: "Export it again to make them from the new tracks."
        case .diskFull: "Free up some space, then export again."
        case .notAllowed:
            "Check in Finder that the song's folder isn't locked and its drive isn't "
                + "read-only, then export again."
        case .unexpected: "Import it again, then export."
        }
    }
}
