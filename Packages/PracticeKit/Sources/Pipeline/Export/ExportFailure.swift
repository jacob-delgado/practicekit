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
    /// Anything else, as its stems gone or damaged: importing it again
    /// makes them again.
    case unexpected

    /// Why an export that threw `error` failed.
    public init(_ error: any Error) {
        switch error {
        case let failure as ExportFailure: self = failure
        case SongExporter.Failure.mixesNotRead: self = .mixesNotRead
        default: self = .unexpected
        }
    }

    /// Why a song whose tuning couldn't be read, throwing `error`, wasn't
    /// exported.
    init(tuningUnread error: any Error) {
        if case SongFile.Failure.damaged(let name) = error {
            self = .tuningDamaged(setAside: name)
        } else {
            self = .tuningUnread
        }
    }

    /// What happened to `song`, then what to do.
    public func explanation(for song: String) -> String {
        switch self {
        case .tuningDamaged(let name):
            "\(song)'s tuning was damaged, so it wasn't exported. The damaged file is kept "
                + "beside the song as \(name). Open the song to set its tuning, then export again."
        case .tuningUnread:
            "\(song)'s tuning couldn't be read, so it wasn't exported. Check that your "
                + "library's drive is connected, then export again."
        case .mixesNotRead:
            "\(song)'s mixes folder couldn't be read, so it wasn't exported. Check that your "
                + "library's drive is connected, then export again."
        case .unexpected:
            "\(song) couldn't be exported. Import it again, then export."
        }
    }
}
